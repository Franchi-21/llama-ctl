"""Parsers and I/O helpers: state TOML, HTTP, Prometheus, GGUF, Docker."""

from __future__ import annotations

import json
import re
import struct
import subprocess
import tomllib
import urllib.request
from pathlib import Path
from typing import Any

from .constants import GGUF_FILE_TYPES, GGUF_INT_FMTS, GGUF_SIZES


def parse_state_file(path: Path) -> dict[str, str]:
    data: dict[str, str] = {}
    if not path.is_file():
        return data
    try:
        with path.open("rb") as f:
            raw = tomllib.load(f)
        if not isinstance(raw, dict):
            return data
        for section, tbl in raw.items():
            if isinstance(tbl, dict):
                prefix = "PROFILE_" if section == "profile" else "LAST_"
                for k, v in tbl.items():
                    if k == "description" and section == "profile":
                        data["PROFILE_DESC"] = "" if v is None else str(v)
                    else:
                        data[f"{prefix}{k.upper()}"] = "" if v is None else str(v)
            else:
                data[str(section)] = "" if tbl is None else str(tbl)
    except Exception:
        pass
    return data


def http_get_json(url: str, timeout: float = 0.8) -> Any:
    try:
        with urllib.request.urlopen(url, timeout=timeout) as resp:
            return json.loads(resp.read().decode("utf-8", errors="replace"))
    except Exception:
        return None


def http_get_text(url: str, timeout: float = 0.8) -> str | None:
    try:
        with urllib.request.urlopen(url, timeout=timeout) as resp:
            return resp.read().decode("utf-8", errors="replace")
    except Exception:
        return None


def parse_prometheus_metrics(raw: str | None) -> dict[str, float]:
    metrics: dict[str, float] = {}
    if not raw:
        return metrics
    for line in raw.splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split()
        if len(parts) < 2:
            continue
        key = parts[0].split("{", 1)[0]
        try:
            metrics[key] = float(parts[-1])
        except ValueError:
            continue
    return metrics


def run_docker_cmd(args: list[str], timeout: float = 2.0) -> str:
    for prefix in (["docker"], ["sudo", "-n", "docker"]):
        try:
            out = subprocess.check_output(
                prefix + args,
                stderr=subprocess.STDOUT,
                timeout=timeout,
                text=True,
            )
            return out
        except Exception:
            continue
    return ""


def read_gguf_metadata(model_path: Path) -> dict[str, Any]:
    """Read essential metadata from the binary GGUF header and total size (including shards)."""
    meta: dict[str, Any] = {
        "name": model_path.stem,
        "arch": "-",
        "size_label": "-",
        "quant": "-",
        "layers": 0,
        "experts": 0,
        "experts_used": 0,
        "ctx_train": 0,
        "embedding": 0,
        "heads": 0,
        "heads_kv": 0,
        "size_gb": 0.0,
        "shards": 1,
    }
    if not model_path.is_file():
        return meta

    shard_match = re.match(r"^(.*)-(\d{5})-of-(\d{5})\.gguf$", model_path.name)
    if shard_match:
        prefix, _, total_s = shard_match.groups()
        shard_files = sorted(model_path.parent.glob(f"{prefix}-*-of-{total_s}.gguf"))
        meta["shards"] = max(len(shard_files), 1)
        total_bytes = sum(f.stat().st_size for f in shard_files if f.is_file())
    else:
        total_bytes = model_path.stat().st_size
    meta["size_gb"] = total_bytes / (1024**3)

    q_match = re.search(
        r"(IQ\d_[A-Z0-9]+|Q\d_[A-Z0-9_]+|BF16|F16|F32|MXFP4|TQ\d_\d)",
        model_path.name,
        re.IGNORECASE,
    )
    if q_match:
        meta["quant"] = q_match.group(1).upper()

    def r_str(f) -> bytes:
        n = struct.unpack("<Q", f.read(8))[0]
        return f.read(n)

    def skip_val(f, t: int) -> None:
        if t == 8:
            n = struct.unpack("<Q", f.read(8))[0]
            f.seek(n, 1)
        elif t == 9:
            et, cnt = struct.unpack("<IQ", f.read(12))
            if et in GGUF_SIZES:
                f.seek(GGUF_SIZES[et] * cnt, 1)
            else:
                for _ in range(cnt):
                    skip_val(f, et)
        elif t in GGUF_SIZES:
            f.seek(GGUF_SIZES[t], 1)

    def r_int(f, t: int) -> int:
        if t in GGUF_INT_FMTS:
            return int(struct.unpack(GGUF_INT_FMTS[t], f.read(GGUF_SIZES[t]))[0])
        skip_val(f, t)
        return 0

    try:
        with model_path.open("rb") as f:
            if f.read(4) != b"GGUF":
                return meta
            ver, _nt, nkv = struct.unpack("<IQQ", f.read(20))
            if ver < 2 or ver > 3:
                return meta
            for _ in range(nkv):
                k = r_str(f).decode("utf-8", "ignore")
                vt = struct.unpack("<I", f.read(4))[0]
                if k == "general.name" and vt == 8:
                    meta["name"] = r_str(f).decode("utf-8", "ignore")
                elif k == "general.architecture" and vt == 8:
                    meta["arch"] = r_str(f).decode("utf-8", "ignore")
                elif k == "general.size_label" and vt == 8:
                    meta["size_label"] = r_str(f).decode("utf-8", "ignore")
                elif k == "general.file_type":
                    ft = r_int(f, vt)
                    if ft in GGUF_FILE_TYPES and meta["quant"] == "-":
                        meta["quant"] = GGUF_FILE_TYPES[ft]
                elif k.endswith(".block_count"):
                    meta["layers"] = r_int(f, vt)
                elif k.endswith(".expert_count"):
                    meta["experts"] = r_int(f, vt)
                elif k.endswith(".expert_used_count"):
                    meta["experts_used"] = r_int(f, vt)
                elif k.endswith(".context_length"):
                    meta["ctx_train"] = r_int(f, vt)
                elif k.endswith(".embedding_length"):
                    meta["embedding"] = r_int(f, vt)
                elif k.endswith(".attention.head_count"):
                    meta["heads"] = r_int(f, vt)
                elif k.endswith(".attention.head_count_kv"):
                    meta["heads_kv"] = r_int(f, vt)
                else:
                    skip_val(f, vt)
    except Exception:
        pass
    return meta
