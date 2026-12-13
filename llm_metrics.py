#!/usr/bin/env python3
"""Interactive TUI monitor (Textual + textual-plotext) and live benchmark for llama-server."""

from __future__ import annotations

import argparse
import collections
import glob
import json
import os
import re
import struct
import subprocess
import sys
import threading
import time
import tomllib
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any

try:
    import psutil
except ImportError:
    psutil = None

try:
    from rich import box
    from rich.console import Console
    from rich.panel import Panel
    from rich.table import Table
    from rich.text import Text
except ImportError:
    print(
        "• Missing Python 'rich' library / Falta la librería 'rich' de Python.\n"
        "  Install / Instalala: sudo pacman -S python-rich  (or pip install rich)",
        file=sys.stderr,
    )
    sys.exit(1)


SCRIPT_DIR = Path(__file__).resolve().parent
CONTAINER_NAME = "IA-Local"

GGUF_FILE_TYPES = {
    0: "F32", 1: "F16", 2: "Q4_0", 3: "Q4_1", 7: "Q8_0", 8: "Q5_0", 9: "Q5_1",
    10: "Q2_K", 11: "Q3_K_S", 12: "Q3_K_M", 13: "Q3_K_L", 14: "Q4_K_S",
    15: "Q4_K_M", 16: "Q5_K_S", 17: "Q5_K_M", 18: "Q6_K", 19: "IQ2_XXS",
    20: "IQ2_XS", 21: "Q2_K_S", 22: "IQ3_XS", 23: "IQ3_XXS", 24: "IQ1_S",
    25: "IQ4_NL", 26: "IQ3_S", 27: "IQ3_M", 28: "IQ2_S", 29: "IQ2_M",
    30: "IQ4_XS", 31: "IQ1_M", 32: "BF16", 36: "TQ1_0", 37: "TQ2_0",
}
GGUF_SIZES = {0: 1, 1: 1, 2: 2, 3: 2, 4: 4, 5: 4, 6: 4, 7: 1, 10: 8, 11: 8, 12: 8}
GGUF_INT_FMTS = {0: "<B", 1: "<b", 2: "<H", 3: "<h", 4: "<I", 5: "<i", 10: "<Q", 11: "<q"}


# ------------------------------------------------------------------------------
# Active llama-ctl TOML theme loader (shared with CLI / fzf)
# ------------------------------------------------------------------------------

DEFAULT_CLI_COLORS = {
    "cyan": "#7dcfff",
    "blue": "#7aa2f7",
    "magenta": "#bb9af7",
    "green": "#9ece6a",
    "yellow": "#e0af68",
    "red": "#f7768e",
    "white": "#c0caf5",
    "muted": "#565f89",
}

DEFAULT_FZF_COLORS = {
    "bg_plus": "#24283b",
    "fg": "#c0caf5",
    "fg_plus": "#ffffff",
    "hl": "#7dcfff",
    "border": "#565f89",
    "label": "#7aa2f7",
    "prompt": "#bb9af7",
    "separator": "#3b4261",
    "gutter": "#1f2335",
}

DEFAULT_STYLE_GLYPHS = {
    "bullet": "•",
    "sub_bullet": "◦",
    "section_bullet": "◆",
}

ANSI_RICH_MAP = {
    "brblack": "bright_black",
    "black": "black",
    "red": "red",
    "green": "green",
    "yellow": "yellow",
    "blue": "blue",
    "magenta": "magenta",
    "cyan": "cyan",
    "white": "white",
}


def _is_hex6(val: str) -> bool:
    s = val.strip().lstrip("#")
    return len(s) == 6 and all(c in "0123456789abcdefABCDEF" for c in s)


def _norm_rich_color(val: str, fallback: str) -> str:
    raw = str(val or "").strip().split(":")[0]
    if not raw:
        return fallback
    low = raw.lower()
    if low in ANSI_RICH_MAP:
        return ANSI_RICH_MAP[low]
    if _is_hex6(raw):
        return "#" + raw.lstrip("#")
    return fallback


class MonitorTheme:
    def __init__(self, name: str, cli: dict[str, str], fzf: dict[str, str], style: dict[str, str], is_ansi: bool) -> None:
        self.name = name
        self.is_ansi = is_ansi
        self.cyan = _norm_rich_color(cli.get("cyan", ""), DEFAULT_CLI_COLORS["cyan"])
        self.blue = _norm_rich_color(cli.get("blue", ""), DEFAULT_CLI_COLORS["blue"])
        self.magenta = _norm_rich_color(cli.get("magenta", ""), DEFAULT_CLI_COLORS["magenta"])
        self.green = _norm_rich_color(cli.get("green", ""), DEFAULT_CLI_COLORS["green"])
        self.yellow = _norm_rich_color(cli.get("yellow", ""), DEFAULT_CLI_COLORS["yellow"])
        self.red = _norm_rich_color(cli.get("red", ""), DEFAULT_CLI_COLORS["red"])
        self.white = _norm_rich_color(cli.get("white", ""), DEFAULT_CLI_COLORS["white"])
        self.muted = _norm_rich_color(cli.get("muted", ""), DEFAULT_CLI_COLORS["muted"])
        self.fzf = dict(fzf)
        self.bullet = str(style.get("bullet") or DEFAULT_STYLE_GLYPHS["bullet"])
        self.sub_bullet = str(style.get("sub_bullet") or DEFAULT_STYLE_GLYPHS["sub_bullet"])
        self.section_bullet = str(style.get("section_bullet") or DEFAULT_STYLE_GLYPHS["section_bullet"])

    def plot_color(self, key: str) -> tuple[int, int, int] | str:
        c = getattr(self, key, self.cyan)
        if isinstance(c, str) and _is_hex6(c):
            h = c.lstrip("#")
            return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))
        fallback_map = {
            "cyan": "cyan",
            "blue": "blue",
            "magenta": "magenta",
            "green": "green",
            "yellow": "yellow",
            "red": "red",
            "white": "white",
            "muted": "gray",
        }
        return fallback_map.get(key, "cyan")

    def build_textual_theme(self) -> tuple[str, Any]:
        if self.is_ansi:
            return ("ansi-dark", None)
        from textual.theme import Theme

        def hex_or(val: str, fb: str) -> str:
            raw = str(val or "").strip().split(":")[0]
            if _is_hex6(raw):
                return "#" + raw.lstrip("#")
            return fb

        slug = re.sub(r"[^a-z0-9_-]+", "-", self.name.lower()).strip("-") or "custom"
        t_name = f"llama-ctl-{slug}"
        theme_obj = Theme(
            name=t_name,
            primary=hex_or(self.blue, DEFAULT_CLI_COLORS["blue"]),
            secondary=hex_or(self.magenta, DEFAULT_CLI_COLORS["magenta"]),
            accent=hex_or(self.cyan, DEFAULT_CLI_COLORS["cyan"]),
            success=hex_or(self.green, DEFAULT_CLI_COLORS["green"]),
            warning=hex_or(self.yellow, DEFAULT_CLI_COLORS["yellow"]),
            error=hex_or(self.red, DEFAULT_CLI_COLORS["red"]),
            foreground=hex_or(self.fzf.get("fg", self.white), DEFAULT_FZF_COLORS["fg"]),
            background=hex_or(self.fzf.get("gutter", ""), DEFAULT_FZF_COLORS["gutter"]),
            surface=hex_or(self.fzf.get("bg_plus", ""), DEFAULT_FZF_COLORS["bg_plus"]),
            panel=hex_or(self.fzf.get("separator", ""), DEFAULT_FZF_COLORS["separator"]),
            dark=True,
        )
        return (t_name, theme_obj)


def _resolve_llama_dir() -> Path:
    env_dir = (os.environ.get("LLAMA_DIR") or "").strip()
    if env_dir:
        return Path(env_dir).expanduser()
    env_file = SCRIPT_DIR / ".env"
    if env_file.is_file():
        try:
            for line in env_file.read_text(encoding="utf-8", errors="ignore").splitlines():
                if line.startswith("LLAMA_DIR="):
                    val = line.split("=", 1)[1].strip().strip('"').strip("'")
                    if val:
                        return Path(val).expanduser()
        except Exception:
            pass
    return Path.home() / ".llama"


def _resolve_theme_toml(spec: str | None) -> Path | None:
    llama_dir = _resolve_llama_dir()
    cleaned = (spec or "").strip()
    if not cleaned:
        cleaned = (os.environ.get("LLAMA_CTL_THEME_OVERRIDE") or os.environ.get("STARTLLM_THEME_OVERRIDE") or "").strip()
    if not cleaned:
        for pref in (llama_dir / "llama-ctl.theme", llama_dir / "startllm.theme"):
            if pref.is_file():
                try:
                    line = pref.read_text(encoding="utf-8", errors="ignore").splitlines()[0].strip()
                    if line:
                        cleaned = line
                        break
                except Exception:
                    pass
    if not cleaned:
        cleaned = "tokyo-night"
    if cleaned.lower() in {"none", "off", "system", "rice", "default-terminal"}:
        cleaned = "terminal"

    direct = Path(cleaned).expanduser()
    if direct.is_file() and direct.suffix.lower() == ".toml":
        return direct
    for d in (llama_dir / "themes", SCRIPT_DIR / "themes"):
        cand1 = d / f"{cleaned}.toml"
        if cand1.is_file():
            return cand1
        cand2 = d / cleaned
        if cand2.is_file() and cand2.suffix.lower() == ".toml":
            return cand2
    fallback = SCRIPT_DIR / "themes" / "tokyo-night.toml"
    return fallback if fallback.is_file() else None


def load_monitor_theme(spec: str | None = None) -> MonitorTheme:
    path = _resolve_theme_toml(spec)
    cli = dict(DEFAULT_CLI_COLORS)
    fzf = dict(DEFAULT_FZF_COLORS)
    style = dict(DEFAULT_STYLE_GLYPHS)
    name = "tokyo-night"
    is_ansi = False

    if path is not None:
        try:
            with path.open("rb") as f:
                data = tomllib.load(f)
            if isinstance(data, dict):
                name = str(data.get("name") or path.stem)
                raw_cli = data.get("cli")
                if isinstance(raw_cli, dict):
                    for k, v in raw_cli.items():
                        if k in cli and v:
                            cli[k] = str(v).strip()
                raw_fzf = data.get("fzf")
                if isinstance(raw_fzf, dict):
                    for k, v in raw_fzf.items():
                        if v:
                            fzf[k] = str(v).strip()
                raw_style = data.get("style")
                if isinstance(raw_style, dict):
                    for k, v in raw_style.items():
                        if k in style and v:
                            style[k] = str(v)
                gutter_val = str(fzf.get("gutter", "")).strip()
                is_ansi = (not _is_hex6(cli.get("cyan", ""))) or gutter_val == "-1"
        except Exception:
            pass
    return MonitorTheme(name=name, cli=cli, fzf=fzf, style=style, is_ansi=is_ansi)


def detect_lang(override: str | None = None) -> str:
    raw = (override or "").strip().lower()
    if not raw:
        raw = (os.environ.get("LLAMA_CTL_LANG") or os.environ.get("STARTLLM_LANG") or "").strip().lower()
    if not raw:
        llama_dir = _resolve_llama_dir()
        for pref in (llama_dir / "llama-ctl.lang", llama_dir / "startllm.lang"):
            if pref.is_file():
                try:
                    line = pref.read_text(encoding="utf-8", errors="ignore").splitlines()[0].strip().lower()
                    if line:
                        raw = line
                        break
                except Exception:
                    pass
    return "en" if raw.startswith("en") else "es"


ACTIVE_LANG: str = detect_lang()


def tr(es: str, en: str) -> str:
    return en if ACTIVE_LANG == "en" else es


ACTIVE_THEME: MonitorTheme = load_monitor_theme()


# ------------------------------------------------------------------------------
# Formatting, file parsing, HTTP, and Docker helpers
# ------------------------------------------------------------------------------


def fmt_int(n: float | int) -> str:
    return f"{int(n):,}".replace(",", ".")


def fmt_mib(mib: float) -> str:
    if mib >= 1024.0:
        return f"{mib / 1024.0:.2f} GB"
    return f"{mib:.1f} MiB"


def color_for_pct(pct: float) -> str:
    if pct >= 90:
        return f"bold {ACTIVE_THEME.red}"
    if pct >= 75:
        return f"bold {ACTIVE_THEME.yellow}"
    if pct >= 50:
        return f"bold {ACTIVE_THEME.cyan}"
    return f"bold {ACTIVE_THEME.green}"


def color_for_tps(tps: float) -> str:
    if tps <= 0.01:
        return f"dim {ACTIVE_THEME.white}"
    if tps >= 40:
        return f"bold {ACTIVE_THEME.green}"
    if tps >= 18:
        return f"bold {ACTIVE_THEME.cyan}"
    if tps >= 8:
        return f"bold {ACTIVE_THEME.yellow}"
    return f"bold {ACTIVE_THEME.magenta}"


def make_bar(pct: float, width: int = 20) -> Text:
    pct = max(0.0, min(100.0, pct))
    filled = int(round((pct / 100.0) * width))
    empty = max(0, width - filled)
    t = Text()
    t.append("█" * filled, style=color_for_pct(pct))
    t.append("░" * empty, style=ACTIVE_THEME.muted)
    return t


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


# ------------------------------------------------------------------------------
# Hardware telemetry + detailed VRAM / RAM / CPU breakdown by process/buffer name
# ------------------------------------------------------------------------------


def _parse_active_dpm_clock(path: Path) -> str | None:
    if not path.is_file():
        return None
    try:
        for line in path.read_text(errors="ignore").splitlines():
            if "*" in line:
                m = re.search(r"(\d+\s*Mhz)", line, re.IGNORECASE)
                if m:
                    return m.group(1)
    except OSError:
        pass
    return None


def read_gpu_stats() -> dict[str, Any]:
    """Read detailed GPU metrics (AMD/Intel sysfs DRM or nvidia-smi)."""
    stats: dict[str, Any] = {
        "available": False,
        "vendor": "GPU",
        "vram_used_mib": 0,
        "vram_total_mib": 0,
        "gtt_used_mib": 0,
        "gtt_total_mib": 0,
        "vram_used_gb": 0.0,
        "vram_total_gb": 0.0,
        "gtt_used_gb": 0.0,
        "gtt_total_gb": 0.0,
        "busy_pct": None,
        "temp_c": None,
        "temp_junction_c": None,
        "temp_mem_c": None,
        "fan_rpm": None,
        "power_w": None,
        "power_cap_w": None,
        "sclk": None,
        "mclk": None,
    }

    for total_path in sorted(glob.glob("/sys/class/drm/card*/device/mem_info_vram_total")):
        dev_dir = Path(total_path).parent
        try:
            total_b = int(Path(total_path).read_text().strip())
            if total_b < 512 * 1024 * 1024:
                continue
            used_p = dev_dir / "mem_info_vram_used"
            used_b = int(used_p.read_text().strip()) if used_p.is_file() else 0
            stats["available"] = True
            stats["vram_total_mib"] = int(round(total_b / (1024**2)))
            stats["vram_used_mib"] = int(round(used_b / (1024**2)))
            stats["vram_total_gb"] = total_b / (1024**3)
            stats["vram_used_gb"] = used_b / (1024**3)

            gtt_tot_p = dev_dir / "mem_info_gtt_total"
            gtt_use_p = dev_dir / "mem_info_gtt_used"
            if gtt_tot_p.is_file():
                gt_b = int(gtt_tot_p.read_text().strip())
                stats["gtt_total_mib"] = int(round(gt_b / (1024**2)))
                stats["gtt_total_gb"] = gt_b / (1024**3)
            if gtt_use_p.is_file():
                gu_b = int(gtt_use_p.read_text().strip())
                stats["gtt_used_mib"] = int(round(gu_b / (1024**2)))
                stats["gtt_used_gb"] = gu_b / (1024**3)

            busy_p = dev_dir / "gpu_busy_percent"
            if busy_p.is_file():
                stats["busy_pct"] = float(busy_p.read_text().strip())

            stats["sclk"] = _parse_active_dpm_clock(dev_dir / "pp_dpm_sclk")
            stats["mclk"] = _parse_active_dpm_clock(dev_dir / "pp_dpm_mclk")

            vendor_p = dev_dir / "vendor"
            if vendor_p.is_file():
                vid = vendor_p.read_text().strip().lower()
                if vid == "0x1002":
                    stats["vendor"] = "AMD GPU"
                elif vid == "0x8086":
                    stats["vendor"] = "Intel GPU"

            for hwmon in sorted(dev_dir.glob("hwmon/hwmon*")):
                for idx_n, field in ((1, "temp_c"), (2, "temp_junction_c"), (3, "temp_mem_c")):
                    tp = hwmon / f"temp{idx_n}_input"
                    if tp.is_file() and stats[field] is None:
                        try:
                            stats[field] = int(tp.read_text().strip()) / 1000.0
                        except ValueError:
                            pass
                fan_p = hwmon / "fan1_input"
                if fan_p.is_file() and stats["fan_rpm"] is None:
                    try:
                        stats["fan_rpm"] = int(fan_p.read_text().strip())
                    except ValueError:
                        pass
                p1 = hwmon / "power1_average"
                if not p1.is_file():
                    p1 = hwmon / "power1_input"
                if p1.is_file() and stats["power_w"] is None:
                    try:
                        stats["power_w"] = int(p1.read_text().strip()) / 1_000_000.0
                    except ValueError:
                        pass
                pcap = hwmon / "power1_cap"
                if pcap.is_file() and stats["power_cap_w"] is None:
                    try:
                        stats["power_cap_w"] = int(pcap.read_text().strip()) / 1_000_000.0
                    except ValueError:
                        pass
            return stats
        except Exception:
            continue

    try:
        out = subprocess.check_output(
            [
                "nvidia-smi",
                "--query-gpu=name,memory.used,memory.total,utilization.gpu,temperature.gpu,power.draw,power.limit",
                "--format=csv,noheader,nounits",
            ],
            stderr=subprocess.DEVNULL,
            timeout=0.6,
            text=True,
        ).strip()
        if out:
            cols = [c.strip() for c in out.splitlines()[0].split(",")]
            if len(cols) >= 6:
                stats["available"] = True
                stats["vendor"] = cols[0] or "NVIDIA GPU"
                stats["vram_used_mib"] = int(round(float(cols[1])))
                stats["vram_total_mib"] = int(round(float(cols[2])))
                stats["vram_used_gb"] = float(cols[1]) / 1024.0
                stats["vram_total_gb"] = float(cols[2]) / 1024.0
                stats["busy_pct"] = float(cols[3])
                stats["temp_c"] = float(cols[4])
                try:
                    stats["power_w"] = float(cols[5])
                except ValueError:
                    pass
                if len(cols) >= 7:
                    try:
                        stats["power_cap_w"] = float(cols[6])
                    except ValueError:
                        pass
                return stats
    except Exception:
        pass

    return stats


def read_cpu_ram_stats(prev_disk: tuple[float, int, int] | None = None) -> tuple[dict[str, Any], tuple[float, int, int] | None]:
    now = time.monotonic()
    new_disk = prev_disk
    disk_r_mbs = 0.0
    disk_w_mbs = 0.0

    if psutil is not None:
        vm = psutil.virtual_memory()
        sw = psutil.swap_memory()
        per_cpu = psutil.cpu_percent(interval=None, percpu=True)
        cpu_avg = sum(per_cpu) / len(per_cpu) if per_cpu else psutil.cpu_percent(interval=None)
        freq = psutil.cpu_freq()
        try:
            dio = psutil.disk_io_counters()
            if dio is not None:
                if prev_disk is not None:
                    dt = max(now - prev_disk[0], 1e-3)
                    disk_r_mbs = max(0.0, (dio.read_bytes - prev_disk[1]) / (1024**2) / dt)
                    disk_w_mbs = max(0.0, (dio.write_bytes - prev_disk[2]) / (1024**2) / dt)
                new_disk = (now, dio.read_bytes, dio.write_bytes)
        except Exception:
            pass
        return (
            {
                "cpu_pct": cpu_avg,
                "per_cpu": per_cpu,
                "cpu_freq_mhz": freq.current if freq else None,
                "cores_phys": psutil.cpu_count(logical=False) or 0,
                "cores_log": psutil.cpu_count(logical=True) or 0,
                "ram_used_gb": vm.used / (1024**3),
                "ram_total_gb": vm.total / (1024**3),
                "ram_pct": vm.percent,
                "swap_used_gb": sw.used / (1024**3),
                "swap_total_gb": sw.total / (1024**3),
                "swap_pct": sw.percent,
                "disk_r_mbs": disk_r_mbs,
                "disk_w_mbs": disk_w_mbs,
            },
            new_disk,
        )

    mem_total = mem_avail = 0
    try:
        for line in Path("/proc/meminfo").read_text().splitlines():
            if line.startswith("MemTotal:"):
                mem_total = int(line.split()[1]) * 1024
            elif line.startswith("MemAvailable:"):
                mem_avail = int(line.split()[1]) * 1024
    except OSError:
        pass
    used = max(mem_total - mem_avail, 0)
    pct = (used / mem_total * 100.0) if mem_total else 0.0
    return (
        {
            "cpu_pct": 0.0,
            "per_cpu": [],
            "cpu_freq_mhz": None,
            "cores_phys": os.cpu_count() or 0,
            "cores_log": os.cpu_count() or 0,
            "ram_used_gb": used / (1024**3),
            "ram_total_gb": mem_total / (1024**3),
            "ram_pct": pct,
            "swap_used_gb": 0.0,
            "swap_total_gb": 0.0,
            "swap_pct": 0.0,
            "disk_r_mbs": 0.0,
            "disk_w_mbs": 0.0,
        },
        new_disk,
    )


def _parse_size_to_mib(val_str: str, unit: str) -> float:
    v = float(val_str)
    u = unit.lower()
    if u in ("kib", "kb"):
        return v / 1024.0
    if u in ("mib", "mb"):
        return v
    if u in ("gib", "gb"):
        return v * 1024.0
    if u in ("b", "bytes"):
        return v / (1024.0 * 1024.0)
    return v


def read_vram_processes() -> list[dict[str, Any]]:
    """List system processes using VRAM/GTT by exact name (DRM fdinfo + nvidia-smi)."""
    procs: list[dict[str, Any]] = []

    # 1. Linux DRM fdinfo (AMD amdgpu / Intel xe/i915)
    seen_clients: set[tuple[int, str]] = set()
    by_pid: dict[int, dict[str, Any]] = {}
    try:
        for pid_dir in Path("/proc").iterdir():
            if not pid_dir.name.isdigit():
                continue
            pid = int(pid_dir.name)
            fdinfo_dir = pid_dir / "fdinfo"
            if not fdinfo_dir.is_dir():
                continue
            try:
                fd_entries = list(fdinfo_dir.iterdir())
            except PermissionError:
                continue
            except OSError:
                continue

            for fdi in fd_entries:
                try:
                    txt = fdi.read_text(errors="ignore")
                except OSError:
                    continue
                if "drm-memory-vram:" not in txt and "drm-memory-gtt:" not in txt:
                    continue
                cid_m = re.search(r"drm-client-id:\s*(\S+)", txt)
                cid = cid_m.group(1) if cid_m else fdi.name
                if (pid, cid) in seen_clients:
                    continue
                seen_clients.add((pid, cid))

                vram_mib = 0.0
                gtt_mib = 0.0
                vm = re.search(r"drm-memory-vram:\s*([0-9.]+)\s*([A-Za-z]+)", txt)
                if vm:
                    vram_mib = _parse_size_to_mib(vm.group(1), vm.group(2))
                gm = re.search(r"drm-memory-gtt:\s*([0-9.]+)\s*([A-Za-z]+)", txt)
                if gm:
                    gtt_mib = _parse_size_to_mib(gm.group(1), gm.group(2))

                if vram_mib < 0.5 and gtt_mib < 0.5:
                    continue

                if pid not in by_pid:
                    try:
                        name = (pid_dir / "comm").read_text(errors="ignore").strip()
                    except OSError:
                        name = f"pid-{pid}"
                    try:
                        cmd = (pid_dir / "cmdline").read_bytes().replace(b"\x00", b" ").decode("utf-8", "ignore").strip()
                    except OSError:
                        cmd = ""
                    by_pid[pid] = {
                        "pid": pid,
                        "name": name,
                        "cmd": cmd[:60],
                        "vram_mib": 0.0,
                        "gtt_mib": 0.0,
                    }
                by_pid[pid]["vram_mib"] += vram_mib
                by_pid[pid]["gtt_mib"] += gtt_mib
    except Exception:
        pass

    # 1b. Linux KFD sysfs (ROCm/HIP processes such as llama-server in Docker)
    kfd_proc = Path("/sys/class/kfd/kfd/proc")
    if kfd_proc.is_dir():
        try:
            for pdir in kfd_proc.iterdir():
                if not pdir.name.isdigit():
                    continue
                pid = int(pdir.name)
                kfd_vram_b = 0
                for vf in pdir.glob("vram_*"):
                    try:
                        kfd_vram_b += int(vf.read_text().strip())
                    except Exception:
                        pass
                kfd_mib = kfd_vram_b / (1024.0 * 1024.0)
                if kfd_mib < 0.5:
                    continue
                if pid not in by_pid:
                    proc_dir = Path(f"/proc/{pid}")
                    try:
                        name = (proc_dir / "comm").read_text(errors="ignore").strip()
                    except OSError:
                        name = f"pid-{pid}"
                    try:
                        cmd = (proc_dir / "cmdline").read_bytes().replace(b"\x00", b" ").decode("utf-8", "ignore").strip()
                    except OSError:
                        cmd = ""
                    by_pid[pid] = {
                        "pid": pid,
                        "name": name,
                        "cmd": cmd[:60],
                        "vram_mib": 0.0,
                        "gtt_mib": 0.0,
                    }
                by_pid[pid]["vram_mib"] = max(by_pid[pid]["vram_mib"], kfd_mib)
        except Exception:
            pass

    if by_pid:
        procs = sorted(by_pid.values(), key=lambda x: (x["vram_mib"], x["gtt_mib"]), reverse=True)
        return procs[:15]

    # 2. Fallback NVIDIA
    try:
        out = subprocess.check_output(
            ["nvidia-smi", "--query-compute-apps=pid,process_name,used_memory", "--format=csv,noheader,nounits"],
            stderr=subprocess.DEVNULL,
            timeout=0.6,
            text=True,
        ).strip()
        for line in out.splitlines():
            cols = [c.strip() for c in line.split(",")]
            if len(cols) >= 3:
                procs.append(
                    {
                        "pid": int(cols[0]),
                        "name": Path(cols[1]).name,
                        "cmd": cols[1][:60],
                        "vram_mib": float(cols[2]),
                        "gtt_mib": 0.0,
                    }
                )
        procs.sort(key=lambda x: x["vram_mib"], reverse=True)
    except Exception:
        pass
    return procs[:15]


def read_top_ram_cpu_processes() -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    """Return (top_ram, top_cpu) with name, PID, RSS MiB, RAM %, CPU %, and thread count."""
    if psutil is None:
        return [], []
    rows: list[dict[str, Any]] = []
    for p in psutil.process_iter(["pid", "name", "memory_info", "memory_percent", "cpu_percent", "num_threads"]):
        try:
            info = p.info
            mem = info.get("memory_info")
            rss_mib = (mem.rss / (1024**2)) if mem else 0.0
            rows.append(
                {
                    "pid": info["pid"],
                    "name": info.get("name") or f"pid-{info['pid']}",
                    "rss_mib": rss_mib,
                    "ram_pct": float(info.get("memory_percent") or 0.0),
                    "cpu_pct": float(info.get("cpu_percent") or 0.0),
                    "threads": int(info.get("num_threads") or 0),
                }
            )
        except (psutil.NoSuchProcess, psutil.AccessDenied, psutil.ZombieProcess):
            continue
    top_ram = sorted(rows, key=lambda x: x["rss_mib"], reverse=True)[:12]
    top_cpu = sorted(rows, key=lambda x: x["cpu_pct"], reverse=True)[:12]
    return top_ram, top_cpu


def parse_llm_memory_breakdown(container_name: str = CONTAINER_NAME) -> dict[str, Any]:
    """Parse llama-server logs to list exactly which buffers/layers reside in VRAM vs RAM/CPU."""
    raw = run_docker_cmd(["logs", "--tail=1500", container_name], timeout=2.5)
    result: dict[str, Any] = {
        "available": bool(raw),
        "offloaded_layers": None,
        "total_layers": None,
        "draft_offloaded_layers": None,
        "draft_total_layers": None,
        "vram_total_mib": 0.0,
        "ram_total_mib": 0.0,
        "items": [],
        "raw_tail": raw.splitlines()[-120:] if raw else [],
    }
    if not raw:
        return result

    # Only parse from the latest server startup if the container restarted
    lines = raw.splitlines()
    start_idx = 0
    for i, ln in enumerate(lines):
        if "common_param: system_info:" in ln or "build:" in ln or "llama_model_load_from_file" in ln:
            start_idx = max(0, i - 4)
    boot_lines = lines[start_idx:]

    def _classify_device(dev: str) -> str:
        d = dev.upper()
        if "HOST" in d or "MAPPED" in d:
            return "RAM (Host/mmap)"
        if "REPACK" in d:
            return "RAM (CPU Repack)"
        if any(k in d for k in ("ROCM", "VULKAN", "CUDA", "METAL", "SYCL", "HIP", "GPU")):
            return "VRAM (GPU)"
        return "RAM (CPU)"

    agg: dict[tuple[str, str], dict[str, Any]] = {}
    seen_exact: set[str] = set()

    def _add_item(component: str, device: str, mib: float, detail: str = "", dedupe_line: str = "") -> None:
        if mib < 0.05:
            return
        if dedupe_line:
            if dedupe_line in seen_exact:
                return
            seen_exact.add(dedupe_line)
        loc = _classify_device(device)
        key = (component, device)
        if key in agg:
            agg[key]["mib"] += mib
            agg[key]["chunks"] += 1
        else:
            agg[key] = {
                "component": component,
                "location": loc,
                "backend": device,
                "mib": mib,
                "detail": detail,
                "chunks": 1,
            }

    # Regexes for modern llama.cpp logs (verbosity >= 4)
    re_offload = re.compile(r"offloaded\s+(\d+)/(\d+)\s+layers\s+to\s+GPU", re.IGNORECASE)
    re_model_buf = re.compile(r"load_tensors:\s+(\S+)\s+model\s+buffer\s+size\s*=\s*([0-9.]+)\s*MiB", re.IGNORECASE)
    re_kv_buf = re.compile(r"(?:llama_kv_cache|kv_cache|llama_kv_cache_unified).*?:\s+(\S+)\s+KV\s+buffer\s+size\s*=\s*([0-9.]+)\s*MiB", re.IGNORECASE)
    re_rs_buf = re.compile(r"llama_memory_recurrent:\s+(\S+)\s+RS\s+buffer\s+size\s*=\s*([0-9.]+)\s*MiB", re.IGNORECASE)
    re_moe_cache = re.compile(r"impl:\s+(\S+)\s+MoE\s+cache\s+size\s*=\s*([0-9.]+)\s*MiB", re.IGNORECASE)
    re_rot_buf = re.compile(r"init_rotation:\s+(\S+)\s+rotation\s+buffer\s+size\s*=\s*([0-9.]+)\s*MiB", re.IGNORECASE)
    re_hnextn_buf = re.compile(r"h_nextn_dev_alloc:\s+(\S+)\s+h_nextn\s+buffer\s+size\s*=\s*([0-9.]+)\s*MiB", re.IGNORECASE)
    re_comp_buf = re.compile(r"(?:sched_reserve|llama_context|graph_reserve).*?:\s+(\S+)\s+compute\s+buffer\s+size\s*=\s*([0-9.]+)\s*MiB", re.IGNORECASE)
    re_out_buf = re.compile(r"(?:llama_context).*?:\s+(\S+)\s+output\s+buffer\s+size\s*=\s*([0-9.]+)\s*MiB", re.IGNORECASE)
    re_clip_buf = re.compile(r"(?:clip|mtmd|mmproj)[^:]*:\s+(\S+)\s+(?:model|compute|vision)?\s*buffer\s+size\s*=\s*([0-9.]+)\s*MiB", re.IGNORECASE)

    phase = "main"
    saw_main_tensors = False

    for ln in boot_lines:
        if "loading draft model" in ln:
            phase = "draft"
            continue
        if saw_main_tensors and ("mtmd_backends:" in ln or "mtmd_model_loader:" in ln):
            phase = "vision"

        m_off = re_offload.search(ln)
        if m_off:
            off_n, tot_n = int(m_off.group(1)), int(m_off.group(2))
            if phase == "draft":
                result["draft_offloaded_layers"] = off_n
                result["draft_total_layers"] = tot_n
            else:
                result["offloaded_layers"] = off_n
                result["total_layers"] = tot_n
            continue

        m = re_model_buf.search(ln)
        if m:
            dev, mib_s = m.group(1), m.group(2)
            if phase == "draft":
                comp = tr("MTP Draft (Pesos)", "MTP Draft (Weights)")
                det = tr("Pesos del modelo draft MTP", "MTP draft model weights")
            else:
                saw_main_tensors = True
                comp = tr("Modelo Principal (Pesos)", "Main Model (Weights)")
                det = tr("Capas / pesos del modelo", "Model layers / weights")
                if "REPACK" in dev.upper():
                    det = tr("Pesos repaqueados AVX/CPU (MoE o capas CPU)", "AVX/CPU repacked weights (MoE or CPU layers)")
                elif "MAPPED" in dev.upper():
                    det = tr("Expertos MoE / capas mapeadas en RAM", "MoE experts / RAM-mapped layers")
            _add_item(comp, dev, float(mib_s), det)
            continue

        m = re_moe_cache.search(ln)
        if m:
            _add_item(
                tr("Caché MoE (--moe-cache)", "MoE Cache (--moe-cache)"),
                m.group(1),
                float(m.group(2)),
                tr("Caché caliente de expertos en VRAM", "Hot expert cache in VRAM"),
            )
            continue

        m = re_hnextn_buf.search(ln)
        if m:
            _add_item(
                "MTP Hidden State (h_nextn)",
                m.group(1),
                float(m.group(2)),
                tr("Buffer de enlace target → draft MTP", "Target → MTP draft link buffer"),
            )
            continue

        m = re_rs_buf.search(ln)
        if m:
            comp = tr("MTP Draft (Estado RS)", "MTP Draft (RS State)") if phase == "draft" else tr("Estado Recurrente (RS/SSM)", "Recurrent State (RS/SSM)")
            _add_item(comp, m.group(1), float(m.group(2)), tr("Memoria de capas recurrentes", "Recurrent layer memory"))
            continue

        m = re_kv_buf.search(ln)
        if m:
            comp = "MTP Draft (KV Cache)" if phase == "draft" else tr("KV Cache (Atención + Indexer)", "KV Cache (Attention + Indexer)")
            _add_item(comp, m.group(1), float(m.group(2)), tr("Memoria de contexto activo", "Active context memory"))
            continue

        m = re_rot_buf.search(ln)
        if m:
            _add_item("Rotation Buffer", m.group(1), float(m.group(2)), tr("Rotación de atención", "Attention rotation"))
            continue

        m = re_clip_buf.search(ln)
        if m:
            _add_item(
                tr("Visión (mmproj/mtmd)", "Vision (mmproj/mtmd)"),
                m.group(1),
                float(m.group(2)),
                tr("Proyector multimodal (compute/pesos)", "Multimodal projector (compute/weights)"),
            )
            continue

        m = re_comp_buf.search(ln)
        if m:
            comp = "MTP Draft (Compute)" if phase == "draft" else "Compute Buffer"
            dedupe = f"compute|{m.group(1)}|{m.group(2)}"
            _add_item(comp, m.group(1), float(m.group(2)), tr("Scratchpad de grafos/batch", "Graph/batch scratchpad"), dedupe_line=dedupe)
            continue

        m = re_out_buf.search(ln)
        if m:
            comp = "MTP Draft (Output)" if phase == "draft" else "Output Logits"
            _add_item(comp, m.group(1), float(m.group(2)), tr("Buffer de logits de salida", "Output logits buffer"))
            continue

    items = list(agg.values())
    for it in items:
        if it["chunks"] > 1:
            it["detail"] = f"{it['detail']} ({it['chunks']} buffers)"
        if it["location"].startswith("VRAM"):
            result["vram_total_mib"] += it["mib"]
        else:
            result["ram_total_mib"] += it["mib"]

    items.sort(key=lambda x: (0 if x["location"].startswith("VRAM") else 1, -x["mib"]))
    result["items"] = items
    return result


# ------------------------------------------------------------------------------
# Live HTTP micro-benchmark (used by `llama-ctl bench` and the `b` key)
# ------------------------------------------------------------------------------


def run_live_benchmark(base_url: str) -> list[dict[str, Any]]:
    """Run 2 live benchmark prompts (short and long) against /v1/chat/completions."""
    tests = [
        {
            "name": tr("Corto (latencia + decode)", "Short (latency + decode)"),
            "prompt": tr(
                "Explicá en exactamente 6 puntos cortos qué es Flash Attention en LLMs.",
                "Explain in exactly 6 short bullet points what Flash Attention is in LLMs.",
            ),
            "max_tokens": 160,
        },
        {
            "name": tr("Largo (prefill + decode)", "Long (prefill + decode)"),
            "prompt": tr(
                "Analizá el siguiente bloque técnico repetido y resumí los 3 conceptos clave en 5 líneas:\n"
                + ("KV Cache cuantizado en Q8_0 reduce el ancho de banda de memoria y permite ventanas largas en VRAM. " * 60),
                "Analyze the following repeated technical block and summarize the 3 key concepts in 5 lines:\n"
                + ("Q8_0 quantized KV Cache reduces memory bandwidth and enables long context windows in VRAM. " * 60),
            ),
            "max_tokens": 160,
        },
    ]
    results: list[dict[str, Any]] = []
    endpoint = f"{base_url.rstrip('/')}/v1/chat/completions"

    for t in tests:
        payload = json.dumps(
            {
                "messages": [{"role": "user", "content": t["prompt"]}],
                "max_tokens": t["max_tokens"],
                "temperature": 0.1,
                "stream": False,
            }
        ).encode("utf-8")
        req = urllib.request.Request(
            endpoint,
            data=payload,
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        t0 = time.monotonic()
        try:
            with urllib.request.urlopen(req, timeout=180) as resp:
                data = json.loads(resp.read().decode("utf-8", errors="replace"))
            elapsed = max(time.monotonic() - t0, 1e-3)
            timings = data.get("timings") or {}
            usage = data.get("usage") or {}
            p_tok = int(timings.get("prompt_n") or usage.get("prompt_tokens") or 0)
            g_tok = int(timings.get("predicted_n") or usage.get("completion_tokens") or 0)
            p_tps = float(timings.get("prompt_per_second") or 0.0)
            g_tps = float(timings.get("predicted_per_second") or (g_tok / elapsed if g_tok else 0.0))
            p_ms = float(timings.get("prompt_ms") or 0.0)
            results.append(
                {
                    "name": t["name"],
                    "ok": True,
                    "prompt_tok": p_tok,
                    "gen_tok": g_tok,
                    "prompt_tps": p_tps,
                    "gen_tps": g_tps,
                    "ttft_ms": p_ms,
                    "elapsed_s": elapsed,
                    "error": "",
                }
            )
        except Exception as exc:
            results.append(
                {
                    "name": t["name"],
                    "ok": False,
                    "prompt_tok": 0,
                    "gen_tok": 0,
                    "prompt_tps": 0.0,
                    "gen_tps": 0.0,
                    "ttft_ms": 0.0,
                    "elapsed_s": time.monotonic() - t0,
                    "error": str(exc),
                }
            )
    return results


def print_cli_benchmark(base_url: str) -> int:
    console = Console()
    health = http_get_json(f"{base_url.rstrip('/')}/health")
    if health is None:
        console.print(
            f"[bold {ACTIVE_THEME.red}]{ACTIVE_THEME.bullet} "
            + tr(
                f"No pude conectar con {base_url}/health. Levantá el servidor primero con: llama-ctl",
                f"Could not connect to {base_url}/health. Start the server first with: llama-ctl",
            )
            + "[/]"
        )
        return 1

    console.print(
        f"[bold {ACTIVE_THEME.cyan}]{ACTIVE_THEME.section_bullet} "
        + tr(
            f"Corriendo benchmark HTTP en vivo contra {base_url}...",
            f"Running live HTTP benchmark against {base_url}...",
        )
        + "[/]"
    )
    gpu_before = read_gpu_stats()
    results = run_live_benchmark(base_url)
    gpu_after = read_gpu_stats()

    tbl = Table(
        title=f"{ACTIVE_THEME.section_bullet} " + tr("Resultados de Benchmark en Vivo (llama-server)", "Live Benchmark Results (llama-server)"),
        box=box.ROUNDED,
        header_style=f"bold {ACTIVE_THEME.cyan}",
    )
    tbl.add_column(tr("Prueba", "Test"), style=f"bold {ACTIVE_THEME.white}")
    tbl.add_column("Prompt", justify="right")
    tbl.add_column("Gen", justify="right")
    tbl.add_column("TTFT", justify="right")
    tbl.add_column("Prefill tok/s", justify="right", style=f"bold {ACTIVE_THEME.yellow}")
    tbl.add_column("Gen tok/s", justify="right", style=f"bold {ACTIVE_THEME.green}")
    tbl.add_column("Total", justify="right")

    for r in results:
        if r["ok"]:
            tbl.add_row(
                r["name"],
                f"{r['prompt_tok']} tok",
                f"{r['gen_tok']} tok",
                f"{r['ttft_ms']:.0f} ms",
                f"{r['prompt_tps']:.1f}",
                f"{r['gen_tps']:.1f}",
                f"{r['elapsed_s']:.2f} s",
            )
        else:
            tbl.add_row(r["name"], "-", "-", "-", "-", f"[{ACTIVE_THEME.red}]ERROR: {r['error'][:35]}[/]", f"{r['elapsed_s']:.1f} s")

    console.print(tbl)
    if gpu_after["available"]:
        extra = f"VRAM: {gpu_after['vram_used_gb']:.2f}/{gpu_after['vram_total_gb']:.1f} GB"
        if gpu_after["temp_c"] is not None:
            extra += f" · Temp: {gpu_after['temp_c']:.0f}°C"
        if gpu_after["power_w"] is not None:
            extra += f" · Power: {gpu_after['power_w']:.0f}W"
        before_lbl = tr("antes", "before")
        console.print(f"[dim]GPU ({gpu_after['vendor']}): {extra} ({before_lbl}: {gpu_before['vram_used_gb']:.2f} GB)[/]")
    return 0


# ------------------------------------------------------------------------------
# Main state collector and time-series buffers
# ------------------------------------------------------------------------------


class MetricsCollector:
    def __init__(self, base_url: str, models_dir: Path, state_file: Path) -> None:
        self.base_url = base_url.rstrip("/")
        self.models_dir = models_dir
        self.state_file = state_file

        self.gguf_cache_key = ""
        self.gguf_meta: dict[str, Any] = {}
        self.prev_disk: tuple[float, int, int] | None = None

        self.prev_pred_tok: float | None = None
        self.prev_pred_sec: float | None = None
        self.prev_prompt_tok: float | None = None
        self.prev_prompt_sec: float | None = None
        self.prev_ts: float | None = None

        self.live_gen_tps = 0.0
        self.live_prompt_tps = 0.0
        self.peak_gen_tps = 0.0
        self.peak_prompt_tps = 0.0
        self.last_active_gen_tps = 0.0

        self.hist_gen: collections.deque[float] = collections.deque(maxlen=120)
        self.hist_prompt: collections.deque[float] = collections.deque(maxlen=120)
        self.hist_gpu_busy: collections.deque[float] = collections.deque(maxlen=120)
        self.hist_vram_pct: collections.deque[float] = collections.deque(maxlen=120)
        self.hist_cpu_pct: collections.deque[float] = collections.deque(maxlen=120)
        self.hist_temp: collections.deque[float] = collections.deque(maxlen=120)
        self.hist_power: collections.deque[float] = collections.deque(maxlen=120)

        # Detected generation turn history
        self._turn_active = False
        self._turn_start = 0.0
        self._turn_p_tok = 0.0
        self._turn_g_tok = 0.0
        self._turn_p_sec = 0.0
        self._turn_g_sec = 0.0
        self.turn_history: collections.deque[dict[str, Any]] = collections.deque(maxlen=25)

        # Cache for heavier data sources (docker logs / fdinfo / processes)
        self._last_heavy_ts = 0.0
        self.llm_breakdown: dict[str, Any] = {"available": False, "items": [], "vram_total_mib": 0.0, "ram_total_mib": 0.0}
        self.vram_procs: list[dict[str, Any]] = []
        self.top_ram_procs: list[dict[str, Any]] = []
        self.top_cpu_procs: list[dict[str, Any]] = []

        if psutil is not None:
            psutil.cpu_percent(interval=None, percpu=True)

    def reset_history(self) -> None:
        self.peak_gen_tps = 0.0
        self.peak_prompt_tps = 0.0
        self.last_active_gen_tps = 0.0
        for dq in (
            self.hist_gen,
            self.hist_prompt,
            self.hist_gpu_busy,
            self.hist_vram_pct,
            self.hist_cpu_pct,
            self.hist_temp,
            self.hist_power,
            self.turn_history,
        ):
            dq.clear()

    def _resolve_model_path(self, state: dict[str, str], props: dict[str, Any] | None) -> Path | None:
        candidates: list[str] = []
        if props and props.get("model_path"):
            candidates.append(re.sub(r"^/models/", "", str(props["model_path"])))
        if state.get("LAST_MODEL_FILE"):
            candidates.append(state["LAST_MODEL_FILE"])
        for rel in candidates:
            p = Path(rel)
            if p.is_file():
                return p
            full = self.models_dir / rel
            if full.is_file():
                return full
        return None

    def _get_gguf_meta(self, model_path: Path | None) -> dict[str, Any]:
        if model_path is None:
            return {}
        key = str(model_path)
        if key != self.gguf_cache_key:
            self.gguf_meta = read_gguf_metadata(model_path)
            self.gguf_cache_key = key
        return self.gguf_meta

    def collect(self, force_heavy: bool = False) -> dict[str, Any]:
        now = time.monotonic()
        state = parse_state_file(self.state_file)
        health = http_get_json(f"{self.base_url}/health")
        props = http_get_json(f"{self.base_url}/props")
        slots = http_get_json(f"{self.base_url}/slots")
        raw_metrics = http_get_text(f"{self.base_url}/metrics")
        metrics = parse_prometheus_metrics(raw_metrics)

        if health is None:
            srv_status = "OFFLINE"
        elif isinstance(health, dict) and health.get("status") == "loading model":
            srv_status = "LOADING"
        else:
            srv_status = "ONLINE"

        slots_list = slots if isinstance(slots, list) else []
        any_processing = any(bool(s.get("is_processing")) for s in slots_list if isinstance(s, dict))

        pred_tok = metrics.get("llamacpp:tokens_predicted_total", 0.0)
        pred_sec = metrics.get("llamacpp:tokens_predicted_seconds_total", 0.0)
        prompt_tok = metrics.get("llamacpp:prompt_tokens_total", 0.0)
        prompt_sec = metrics.get("llamacpp:prompt_seconds_total", 0.0)

        gen_delta_tok = 0.0
        prompt_delta_tok = 0.0
        gen_delta_sec = 0.0
        prompt_delta_sec = 0.0

        if self.prev_pred_tok is not None and self.prev_ts is not None:
            dt = max(now - self.prev_ts, 1e-3)
            gen_delta_tok = max(0.0, pred_tok - self.prev_pred_tok)
            gen_delta_sec = max(0.0, pred_sec - (self.prev_pred_sec or 0.0))
            prompt_delta_tok = max(0.0, prompt_tok - (self.prev_prompt_tok or 0.0))
            prompt_delta_sec = max(0.0, prompt_sec - (self.prev_prompt_sec or 0.0))

            if gen_delta_tok > 0:
                self.live_gen_tps = (gen_delta_tok / gen_delta_sec) if gen_delta_sec > 1e-4 else (gen_delta_tok / dt)
                self.last_active_gen_tps = self.live_gen_tps
                self.peak_gen_tps = max(self.peak_gen_tps, self.live_gen_tps)
            else:
                self.live_gen_tps = 0.0

            if prompt_delta_tok > 0:
                self.live_prompt_tps = (
                    (prompt_delta_tok / prompt_delta_sec) if prompt_delta_sec > 1e-4 else (prompt_delta_tok / dt)
                )
                self.peak_prompt_tps = max(self.peak_prompt_tps, self.live_prompt_tps)
            elif not any_processing:
                self.live_prompt_tps = 0.0

        self.prev_pred_tok = pred_tok
        self.prev_pred_sec = pred_sec
        self.prev_prompt_tok = prompt_tok
        self.prev_prompt_sec = prompt_sec
        self.prev_ts = now

        if srv_status == "ONLINE":
            if gen_delta_tok > 0:
                activity = "GENERATING"
            elif prompt_delta_tok > 0 or any_processing:
                activity = "PREFILL"
            else:
                activity = "IDLE"
        else:
            activity = srv_status

        # Turn tracking
        if activity in ("PREFILL", "GENERATING"):
            if not self._turn_active:
                self._turn_active = True
                self._turn_start = now
                self._turn_p_tok = 0.0
                self._turn_g_tok = 0.0
                self._turn_p_sec = 0.0
                self._turn_g_sec = 0.0
            self._turn_p_tok += prompt_delta_tok
            self._turn_g_tok += gen_delta_tok
            self._turn_p_sec += prompt_delta_sec
            self._turn_g_sec += gen_delta_sec
        elif self._turn_active:
            dur = max(now - self._turn_start, 0.1)
            if self._turn_g_tok > 0 or self._turn_p_tok > 0:
                self.turn_history.appendleft(
                    {
                        "time": time.strftime("%H:%M:%S"),
                        "p_tok": int(self._turn_p_tok),
                        "g_tok": int(self._turn_g_tok),
                        "p_tps": (self._turn_p_tok / self._turn_p_sec) if self._turn_p_sec > 1e-4 else 0.0,
                        "g_tps": (self._turn_g_tok / self._turn_g_sec) if self._turn_g_sec > 1e-4 else (self._turn_g_tok / dur),
                        "dur": dur,
                    }
                )
            self._turn_active = False

        gpu = read_gpu_stats()
        sys_info, self.prev_disk = read_cpu_ram_stats(self.prev_disk)

        vram_pct = (gpu["vram_used_gb"] / gpu["vram_total_gb"] * 100.0) if gpu["vram_total_gb"] > 0 else 0.0
        self.hist_gen.append(self.live_gen_tps)
        self.hist_prompt.append(self.live_prompt_tps)
        self.hist_gpu_busy.append(float(gpu["busy_pct"] or 0.0))
        self.hist_vram_pct.append(vram_pct)
        self.hist_cpu_pct.append(float(sys_info["cpu_pct"] or 0.0))
        self.hist_temp.append(float(gpu["temp_c"] or 0.0))
        self.hist_power.append(float(gpu["power_w"] or 0.0))

        # Refresh heavy tables every 2.5s (VRAM/RAM/CPU processes and llama-server buffers)
        if force_heavy or (now - self._last_heavy_ts) >= 2.5:
            self._last_heavy_ts = now
            self.llm_breakdown = parse_llm_memory_breakdown(CONTAINER_NAME)
            self.vram_procs = read_vram_processes()
            self.top_ram_procs, self.top_cpu_procs = read_top_ram_cpu_processes()
            # Under Vulkan inside Docker, /proc/<pid>/fdinfo is owned by root (PermissionError).
            # Inject llama-server using real startup buffers (or GPU delta).
            if not any("llama-server" in (p.get("name") or "") for p in self.vram_procs):
                llama_proc = next((p for p in self.top_ram_procs if "llama-server" in (p.get("name") or "")), None)
                if llama_proc is not None:
                    llm_vram = float(self.llm_breakdown.get("vram_total_mib") or 0.0)
                    src_note = "IA-Local (Docker · buffers reales de arranque)"
                    if llm_vram < 1.0 and gpu.get("vram_used_mib"):
                        other_vram = sum(float(p.get("vram_mib") or 0.0) for p in self.vram_procs)
                        llm_vram = max(0.0, float(gpu["vram_used_mib"]) - other_vram)
                        src_note = "IA-Local (Docker · estimado por delta VRAM)"
                    if llm_vram >= 1.0:
                        self.vram_procs.append(
                            {
                                "pid": llama_proc["pid"],
                                "name": llama_proc["name"],
                                "cmd": src_note,
                                "vram_mib": llm_vram,
                                "gtt_mib": 0.0,
                            }
                        )
                        self.vram_procs.sort(key=lambda x: (x["vram_mib"], x["gtt_mib"]), reverse=True)

        model_path = self._resolve_model_path(state, props)
        gguf = self._get_gguf_meta(model_path)

        return {
            "state": state,
            "props": props or {},
            "slots": slots_list,
            "metrics": metrics,
            "has_metrics": raw_metrics is not None,
            "activity": activity,
            "gguf": gguf,
            "model_path": model_path,
            "gpu": gpu,
            "sys": sys_info,
            "llm_breakdown": self.llm_breakdown,
            "vram_procs": self.vram_procs,
            "top_ram_procs": self.top_ram_procs,
            "top_cpu_procs": self.top_cpu_procs,
        }


# ------------------------------------------------------------------------------
# Reusable Rich renderers (used by both Textual and --once)
# ------------------------------------------------------------------------------


def build_status_banner(collector: MetricsCollector, snap: dict[str, Any], paused: bool = False) -> Panel:
    act = snap["activity"]
    b_dot = ACTIVE_THEME.bullet
    b_sec = ACTIVE_THEME.section_bullet
    badges = {
        "GENERATING": (f"{b_dot} " + tr("GENERANDO", "GENERATING"), f"bold black on {ACTIVE_THEME.green}"),
        "PREFILL": (f"{b_dot} PREFILL", f"bold black on {ACTIVE_THEME.yellow}"),
        "IDLE": (f"{b_dot} IDLE", f"bold {ACTIVE_THEME.green}"),
        "LOADING": (f"{b_dot} " + tr("CARGANDO", "LOADING"), f"bold black on {ACTIVE_THEME.cyan}"),
        "OFFLINE": (f"{b_dot} OFFLINE", f"bold white on {ACTIVE_THEME.red}"),
    }
    badge_txt, badge_style = badges.get(act, (f"{b_dot} " + tr("DESCONOCIDO", "UNKNOWN"), f"bold {ACTIVE_THEME.white}"))
    state = snap["state"]
    mode = "Router" if state.get("LAST_ROUTER_MODE") == "true" else "Single"
    backend = (state.get("LAST_BACKEND") or "gpu").upper()

    t = Text()
    t.append(f" {b_sec} LLAMA.CPP LIVE MONITOR ", style=f"bold {ACTIVE_THEME.cyan}")
    t.append("│ ", style=ACTIVE_THEME.muted)
    t.append(f" {badge_txt} ", style=badge_style)
    if paused:
        t.append(f" {b_dot} " + tr("PAUSADO", "PAUSED") + " ", style=f"bold black on {ACTIVE_THEME.yellow}")
    t.append(" │ ", style=ACTIVE_THEME.muted)
    t.append(f"{collector.base_url}", style=f"bold {ACTIVE_THEME.white}")
    t.append(f"  [{backend} · {mode} · {ACTIVE_THEME.name}]", style=ACTIVE_THEME.magenta)
    t.append("  │  ", style=ACTIVE_THEME.muted)
    t.append(f"GEN {collector.live_gen_tps:.1f} tok/s", style=color_for_tps(collector.live_gen_tps))
    t.append(" · ", style=ACTIVE_THEME.muted)
    t.append(f"{tr('PICO', 'PEAK')} {collector.peak_gen_tps:.1f}", style=ACTIVE_THEME.green)
    t.append("  │  ", style=ACTIVE_THEME.muted)
    t.append(time.strftime("%H:%M:%S"), style=ACTIVE_THEME.cyan)
    return Panel(t, box=box.ROUNDED, border_style=ACTIVE_THEME.cyan, padding=(0, 1))


def build_model_panel(snap: dict[str, Any]) -> Panel:
    gguf = snap["gguf"]
    props = snap["props"]
    state = snap["state"]
    br = snap["llm_breakdown"]

    model_name = gguf.get("name") or state.get("LAST_MODEL_FILE") or tr("Sin detectar", "Not detected")
    if state.get("LAST_ROUTER_MODE") == "true" and not props.get("model_path"):
        model_name = tr("Modo Router (carga bajo demanda)", "Router Mode (load on demand)")

    layers = gguf.get("layers", 0)
    experts = gguf.get("experts", 0)
    experts_used = gguf.get("experts_used", 0)
    dgs = props.get("default_generation_settings") or {}
    active_ctx = dgs.get("n_ctx") or state.get("LAST_CTX_SIZE") or "-"

    tbl = Table.grid(padding=(0, 1), expand=True)
    tbl.add_column(style=f"bold {ACTIVE_THEME.cyan}", width=15, no_wrap=True)
    tbl.add_column(style=ACTIVE_THEME.white, overflow="ellipsis")

    tbl.add_row(tr("Modelo:", "Model:"), Text(str(model_name), style=f"bold {ACTIVE_THEME.white}"))
    arch_str = f"{gguf.get('arch', '-')} ({gguf.get('size_label', '-')}) · [bold {ACTIVE_THEME.yellow}]{gguf.get('quant', '-')}[/]"
    tbl.add_row(tr("Arquitectura:", "Architecture:"), arch_str)

    size_gb = gguf.get("size_gb", 0.0)
    shards = gguf.get("shards", 1)
    size_str = f"[bold {ACTIVE_THEME.green}]{size_gb:.2f} GB[/]" if size_gb > 0 else "-"
    if shards > 1:
        size_str += f" [dim]({shards} shards)[/]"
    tbl.add_row(tr("Peso disco:", "Disk size:"), size_str)

    if br.get("offloaded_layers") is not None:
        off_l = br["offloaded_layers"]
        tot_l = br["total_layers"]
        layers_str = f"[bold {ACTIVE_THEME.green}]{off_l}/{tot_l} {tr('en VRAM', 'in VRAM')}[/]"
    else:
        layers_str = f"[bold {ACTIVE_THEME.magenta}]{layers}[/] {tr('bloques', 'blocks')}" if layers else f"[dim]{tr('desconocido', 'unknown')}[/]"
    if experts > 0:
        layers_str += f" · [bold {ACTIVE_THEME.yellow}]MoE {experts} exp ({experts_used} act)[/]"
    tbl.add_row(tr("Capas / MoE:", "Layers / MoE:"), layers_str)

    ctx_str = f"[bold {ACTIVE_THEME.cyan}]{active_ctx}[/]"
    if gguf.get("ctx_train"):
        ctx_str += f" [dim]({tr('nativo', 'native')}: {fmt_int(gguf['ctx_train'])})[/]"
    tbl.add_row(tr("Contexto:", "Context:"), ctx_str)

    if br.get("available"):
        tbl.add_row(
            tr("LLM en Mem:", "LLM Memory:"),
            f"[bold {ACTIVE_THEME.green}]VRAM {fmt_mib(br['vram_total_mib'])}[/] · [bold {ACTIVE_THEME.yellow}]RAM {fmt_mib(br['ram_total_mib'])}[/]",
        )

    extras = []
    if state.get("LAST_MMPROJ_FILE"):
        extras.append(f"[{ACTIVE_THEME.green}]{tr('Visión', 'Vision')}[/]: {Path(state['LAST_MMPROJ_FILE']).name}")
    if state.get("LAST_MTP_FILE"):
        extras.append(f"[{ACTIVE_THEME.yellow}]MTP[/]: {Path(state['LAST_MTP_FILE']).name}")
    elif state.get("LAST_SPEC_TYPE") and state.get("LAST_SPEC_TYPE") != "none":
        extras.append(f"[{ACTIVE_THEME.yellow}]Spec[/]: {state['LAST_SPEC_TYPE']}")
    tbl.add_row(tr("Módulos:", "Modules:"), " · ".join(extras) if extras else f"[dim]{tr('Solo texto', 'Text only')}[/]")
    return Panel(tbl, title=f"{ACTIVE_THEME.section_bullet} {tr('Modelo y Distribución', 'Model & Placement')}", box=box.ROUNDED, border_style=ACTIVE_THEME.magenta)


def build_hw_summary_panel(snap: dict[str, Any]) -> Panel:
    m = snap["metrics"]
    gpu = snap["gpu"]
    sys_info = snap["sys"]

    kv_pct = m.get("llamacpp:kv_cache_usage_ratio", 0.0) * 100.0
    kv_tok = int(m.get("llamacpp:kv_cache_tokens", 0))

    tbl = Table.grid(padding=(0, 1), expand=True)
    tbl.add_column(style="bold yellow", width=11, no_wrap=True)
    tbl.add_column(width=15, no_wrap=True)
    tbl.add_column(style="white", overflow="ellipsis")

    tbl.add_row("KV Cache:", make_bar(kv_pct, 14), f"[{color_for_pct(kv_pct)}]{kv_pct:6.2f}%[/] ({fmt_int(kv_tok)} tok)")

    if gpu["available"] and gpu["vram_total_gb"] > 0:
        v_pct = (gpu["vram_used_mib"] / gpu["vram_total_mib"] * 100.0) if gpu.get("vram_total_mib") else (gpu["vram_used_gb"] / gpu["vram_total_gb"] * 100.0)
        v_used_m = gpu.get("vram_used_mib") or int(round(gpu["vram_used_gb"] * 1024))
        v_tot_m = gpu.get("vram_total_mib") or int(round(gpu["vram_total_gb"] * 1024))
        extra = f"{v_used_m}/{v_tot_m} MiB"
        if gpu["busy_pct"] is not None:
            extra += f" · GPU {gpu['busy_pct']:.0f}%"
        tbl.add_row("VRAM GPU:", make_bar(v_pct, 14), f"[{color_for_pct(v_pct)}]{v_pct:6.2f}%[/] {extra}")

        if gpu["gtt_total_gb"] > 0:
            g_pct = (gpu["gtt_used_mib"] / gpu["gtt_total_mib"] * 100.0) if gpu.get("gtt_total_mib") else (gpu["gtt_used_gb"] / gpu["gtt_total_gb"] * 100.0)
            g_used_m = gpu.get("gtt_used_mib") or int(round(gpu["gtt_used_gb"] * 1024))
            g_tot_m = gpu.get("gtt_total_mib") or int(round(gpu["gtt_total_gb"] * 1024))
            tbl.add_row(
                "GTT (RAM):",
                make_bar(g_pct, 14),
                f"[{color_for_pct(g_pct)}]{g_pct:6.2f}%[/] {g_used_m}/{g_tot_m} MiB",
            )

        sp = [f"[dim]{gpu['vendor']}[/]"]
        if gpu["temp_c"] is not None:
            tc = "bright_red" if gpu["temp_c"] >= 85 else ("yellow" if gpu["temp_c"] >= 70 else "cyan")
            sp.append(f"[{tc}]{gpu['temp_c']:.0f}°C[/]")
        if gpu["temp_junction_c"] is not None:
            sp.append(f"[dim]junc {gpu['temp_junction_c']:.0f}°C[/]")
        if gpu["power_w"] is not None:
            pw = f"{gpu['power_w']:.0f}W"
            if gpu["power_cap_w"]:
                pw += f"/{gpu['power_cap_w']:.0f}W"
            sp.append(f"[magenta]{pw}[/]")
        if gpu["fan_rpm"] is not None:
            sp.append(f"[dim]{gpu['fan_rpm']} RPM[/]")
        if gpu["sclk"]:
            sp.append(f"[dim]SCLK {gpu['sclk']}[/]")
        tbl.add_row(tr("Sensores:", "Sensors:"), Text(""), " · ".join(sp))
    else:
        tbl.add_row("VRAM GPU:", Text("─" * 14, style=ACTIVE_THEME.muted), f"[dim]{tr('No detectada', 'Not detected')}[/]")

    ram_pct = sys_info["ram_pct"]
    tbl.add_row(
        "RAM Host:",
        make_bar(ram_pct, 14),
        f"[{color_for_pct(ram_pct)}]{ram_pct:6.2f}%[/] {sys_info['ram_used_gb']:.2f}/{sys_info['ram_total_gb']:.2f} GB",
    )
    cpu_pct = sys_info["cpu_pct"]
    c_str = f"{sys_info['cores_phys']}c/{sys_info['cores_log']}t" if sys_info["cores_phys"] else ""
    if sys_info.get("cpu_freq_mhz"):
        c_str += f" @ {sys_info['cpu_freq_mhz'] / 1000:.2f} GHz"
    tbl.add_row("CPU Host:", make_bar(cpu_pct, 14), f"[{color_for_pct(cpu_pct)}]{cpu_pct:6.2f}%[/] [dim]{c_str}[/]")
    if sys_info["swap_total_gb"] > 0 or sys_info["disk_r_mbs"] > 0.1 or sys_info["disk_w_mbs"] > 0.1:
        tbl.add_row(
            "Swap/IO:",
            Text(""),
            f"Swap {sys_info['swap_used_gb']:.1f}/{sys_info['swap_total_gb']:.1f} GB · Disk R {sys_info['disk_r_mbs']:.1f} / W {sys_info['disk_w_mbs']:.1f} MB/s",
        )
    return Panel(tbl, title=f"{ACTIVE_THEME.section_bullet} {tr('Memoria y Sensores', 'Memory & Sensors')}", box=box.ROUNDED, border_style=ACTIVE_THEME.yellow)


def build_cpu_cores_panel(snap: dict[str, Any]) -> Panel:
    per_cpu = snap["sys"].get("per_cpu") or []
    if not per_cpu:
        return Panel(
            f"[dim]{tr('psutil no disponible para métricas por núcleo.', 'psutil unavailable for per-core metrics.')}[/]",
            title=f"{ACTIVE_THEME.section_bullet} {tr('CPU por Núcleo', 'Per-Core CPU')}",
            box=box.ROUNDED,
            border_style=ACTIVE_THEME.cyan,
        )

    cols = 4 if len(per_cpu) >= 8 else 2
    tbl = Table.grid(padding=(0, 2), expand=True)
    for _ in range(cols):
        tbl.add_column(no_wrap=True)

    rows_needed = (len(per_cpu) + cols - 1) // cols
    for r in range(rows_needed):
        row_cells = []
        for c in range(cols):
            idx = r + c * rows_needed
            if idx < len(per_cpu):
                pct = per_cpu[idx]
                cell = Text()
                cell.append(f"C{idx:02d} ", style=f"bold {ACTIVE_THEME.cyan}")
                cell.append_text(make_bar(pct, 10))
                cell.append(f" {pct:4.0f}%", style=color_for_pct(pct))
                row_cells.append(cell)
            else:
                row_cells.append(Text(""))
        tbl.add_row(*row_cells)
    return Panel(
        tbl,
        title=f"{ACTIVE_THEME.section_bullet} {tr(f'Uso por Núcleo de CPU ({len(per_cpu)} hilos)', f'CPU Per-Core Usage ({len(per_cpu)} threads)')}",
        box=box.ROUNDED,
        border_style=ACTIVE_THEME.cyan,
    )


def build_config_panel(snap: dict[str, Any]) -> Panel:
    st = snap["state"]
    tbl = Table.grid(padding=(0, 2), expand=True)
    tbl.add_column(style=f"bold {ACTIVE_THEME.blue}", width=18, no_wrap=True)
    tbl.add_column(style=ACTIVE_THEME.white)
    tbl.add_column(style=f"bold {ACTIVE_THEME.blue}", width=18, no_wrap=True)
    tbl.add_column(style=ACTIVE_THEME.white)

    pairs = [
        (tr("Backend / Puerto", "Backend / Port"), f"{st.get('LAST_BACKEND', '-')} : {st.get('LAST_PORT', '-')}", "GPU Layers (-ngl)", st.get("LAST_NGL", "-")),
        (tr("Contexto (-c)", "Context (-c)"), st.get("LAST_CTX_SIZE", "-"), "KV Cache (K/V)", f"{st.get('LAST_KV_K', '-')}/{st.get('LAST_KV_V', '-')}"),
        ("Flash Attention", st.get("LAST_FLASH_ATTN", "-"), "SWA Full / KV GPU", f"swa={st.get('LAST_SWA_FULL', 'auto')} · kv_gpu={st.get('LAST_KV_OFFLOAD', 'on')}"),
        ("Batch / Ubatch", f"{st.get('LAST_BATCH', '-')} / {st.get('LAST_UBATCH', '-')}", "Load Mode (-lm)", st.get("LAST_LOAD_MODE", "-")),
        ("Threads (g/b)", f"{st.get('LAST_THREADS', '-')} / {st.get('LAST_THREADS_BATCH', '-')}", "Poll / Prio / Pin", f"poll={st.get('LAST_POLL', 'auto')} · prio={st.get('LAST_PRIO', 'auto')} · strict={st.get('LAST_CPU_STRICT', 'off')}"),
        ("MoE Offload", f"cpu-moe={st.get('LAST_CPU_MOE', 'off')} · ncmoe={st.get('LAST_N_CPU_MOE', '0')} · cache={st.get('LAST_MOE_CACHE_MIB', '0')} MiB", "Speculative / MTP", f"{st.get('LAST_SPEC_TYPE', 'none')} · ngld={st.get('LAST_MTP_NGL', '-')} · n={st.get('LAST_MTP_N_MIN', 'auto')}..{st.get('LAST_MTP_N_MAX', '-')} · p={st.get('LAST_MTP_P_MIN', 'auto')}"),
        ("Prompt Cache", f"reuse={st.get('LAST_CACHE_REUSE', '-')} tok · RAM={st.get('LAST_CACHE_RAM', '-')} MiB", "Slots / Auto-Fit", f"np={st.get('LAST_PARALLEL', '1')} · fit={st.get('LAST_FIT', 'on')} ({st.get('LAST_FIT_TARGET', '-')} MiB)"),
        ("ROCm Tuning", f"graphs={st.get('LAST_HIP_GRAPHS', 'auto')} · blasLt={st.get('LAST_HIPBLASLT', 'auto')} · sdma={st.get('LAST_HSA_SDMA', 'auto')}", "Vulkan Tuning", f"host={st.get('LAST_VK_HOST_MEM', 'auto')} · coopmat={st.get('LAST_VK_COOPMAT', 'auto')}"),
        ("Think / Sampling", f"think={st.get('LAST_THINK', '-')} · T={st.get('LAST_TEMP', 'auto')} P={st.get('LAST_TOP_P', 'auto')}", "Extra CLI Args", st.get("LAST_EXTRA_ARGS") or tr("ninguno", "none")),
    ]
    for a, b, c, d in pairs:
        tbl.add_row(a, b, c, d)
    return Panel(tbl, title=f"{ACTIVE_THEME.section_bullet} {tr('Configuración Activa del Servidor', 'Active Server Configuration')}", box=box.ROUNDED, border_style=ACTIVE_THEME.blue)


def build_perf_kpi_panel(collector: MetricsCollector, snap: dict[str, Any]) -> Panel:
    m = snap["metrics"]
    gpu = snap["gpu"]
    pred_tok = m.get("llamacpp:tokens_predicted_total", 0.0)
    pred_sec = m.get("llamacpp:tokens_predicted_seconds_total", 0.0)
    prompt_tok = m.get("llamacpp:prompt_tokens_total", 0.0)
    prompt_sec = m.get("llamacpp:prompt_seconds_total", 0.0)
    avg_gen = (pred_tok / pred_sec) if pred_sec > 0 else m.get("llamacpp:predicted_tokens_seconds", 0.0)
    avg_prompt = (prompt_tok / prompt_sec) if prompt_sec > 0 else m.get("llamacpp:prompt_tokens_seconds", 0.0)
    pw = gpu.get("power_w") or 0.0
    eff = (collector.live_gen_tps / pw) if (pw > 1.0 and collector.live_gen_tps > 0.1) else 0.0

    t = Text()
    t.append(tr("GEN VIVO: ", "LIVE GEN: "), style=f"bold {ACTIVE_THEME.white}")
    t.append(f"{collector.live_gen_tps:5.1f} tok/s", style=color_for_tps(collector.live_gen_tps))
    t.append(tr("  │  PROMPT VIVO: ", "  │  LIVE PROMPT: "), style=f"bold {ACTIVE_THEME.white}")
    t.append(f"{collector.live_prompt_tps:6.1f} tok/s", style=f"bold {ACTIVE_THEME.yellow}" if collector.live_prompt_tps > 0 else "dim")
    t.append(tr("  │  PROM GEN: ", "  │  AVG GEN: "), style=f"bold {ACTIVE_THEME.white}")
    t.append(f"{avg_gen:5.1f} tok/s", style=ACTIVE_THEME.cyan)
    t.append(tr("  │  PICO: ", "  │  PEAK: "), style=f"bold {ACTIVE_THEME.white}")
    t.append(f"{collector.peak_gen_tps:5.1f} tok/s", style=f"bold {ACTIVE_THEME.green}")
    t.append(tr("  │  EFICIENCIA: ", "  │  EFFICIENCY: "), style=f"bold {ACTIVE_THEME.white}")
    t.append(f"{eff:.2f} tok/s/W" if eff > 0 else "-", style=ACTIVE_THEME.magenta)
    t.append(f"  │  {tr('TOTALES', 'TOTALS')}: {fmt_int(prompt_tok)} in / {fmt_int(pred_tok)} out", style="dim")
    return Panel(t, title=f"{ACTIVE_THEME.section_bullet} {tr('KPIs de Inferencia', 'Inference KPIs')}", box=box.ROUNDED, border_style=ACTIVE_THEME.green)


# ------------------------------------------------------------------------------
# Textual + textual-plotext TUI app
# ------------------------------------------------------------------------------


def run_textual_app(collector: MetricsCollector, interval: float) -> int:
    try:
        from textual import work
        from textual.app import App, ComposeResult
        from textual.binding import Binding
        from textual.containers import Container, Horizontal, Vertical, VerticalScroll
        from textual.widgets import Button, DataTable, Footer, RichLog, Static, TabbedContent, TabPane
        from textual_plotext import PlotextPlot
    except ImportError as exc:
        print(
            f"{ACTIVE_THEME.bullet} "
            + tr(
                f"Faltan librerías para la interfaz gráfica interactiva ({exc}).\n"
                "   Instalalas con alguno de estos comandos:\n"
                "     • pip / venv:     pip install --user textual textual-plotext\n"
                "     • uv tool / pip:  uv pip install --system textual textual-plotext\n"
                "     • Arch / AUR:     paru -S python-textual python-plotext\n"
                "   (También podés usar --once o --bench sin Textual).",
                f"Missing libraries for interactive TUI ({exc}).\n"
                "   Install with one of:\n"
                "     • pip / venv:     pip install --user textual textual-plotext\n"
                "     • uv tool / pip:  uv pip install --system textual textual-plotext\n"
                "     • Arch / AUR:     paru -S python-textual python-plotext\n"
                "   (You can also use --once or --bench without Textual).",
            ),
            file=sys.stderr,
        )
        return 1

    class LLMMetricsApp(App):
        TITLE = "llama-ctl monitor"
        CSS = """
        Screen {
            layout: vertical;
        }
        #banner {
            height: 3;
            margin: 0 1;
        }
        TabbedContent {
            height: 1fr;
        }
        TabPane {
            padding: 0 1;
        }
        .row-2 {
            layout: horizontal;
            height: auto;
        }
        .col-half {
            width: 1fr;
            height: auto;
        }
        .plot-box {
            height: 14;
            border: round $accent;
            margin: 0 0 1 0;
        }
        .plot-tall {
            height: 16;
            border: round $accent;
            margin: 0 0 1 0;
        }
        .plot-half {
            width: 1fr;
            height: 15;
            border: round $accent;
            margin: 0 1 1 0;
        }
        .section-title {
            text-style: bold;
            color: $accent;
            margin: 1 0 0 0;
        }
        DataTable {
            height: auto;
            max-height: 14;
            margin: 0 0 1 0;
        }
        #logs-view {
            height: 1fr;
            border: round $primary;
        }
        #bench-bar {
            height: 3;
            margin: 1 0;
        }
        """

        BINDINGS = [
            Binding("1", "switch_tab('tab-overview')", tr("1 Resumen", "1 Overview"), show=True),
            Binding("2", "switch_tab('tab-perf')", tr("2 Gráficos", "2 Charts"), show=True),
            Binding("3", "switch_tab('tab-hw')", "3 HW/VRAM/RAM", show=True),
            Binding("4", "switch_tab('tab-slots')", "4 Slots/KV", show=True),
            Binding("5", "switch_tab('tab-logs')", "5 Logs", show=True),
            Binding("6", "switch_tab('tab-config')", "6 Config/Bench", show=True),
            Binding("p", "toggle_pause", tr("Pausar", "Pause"), show=True),
            Binding("r", "reset_stats", "Reset", show=True),
            Binding("b", "run_bench", "Bench", show=True),
            Binding("q", "quit", tr("Salir", "Quit"), show=True),
        ]

        def __init__(self) -> None:
            super().__init__()
            self.paused = False
            self.bench_running = False
            self._log_stop = threading.Event()
            self._log_proc: subprocess.Popen[str] | None = None
            self.last_snap: dict[str, Any] | None = None

        def compose(self) -> ComposeResult:
            b_sec = ACTIVE_THEME.section_bullet
            b_dot = ACTIVE_THEME.bullet
            yield Static(id="banner")
            with TabbedContent(initial="tab-overview", id="tabs"):
                with TabPane(tr("1 Resumen", "1 Overview"), id="tab-overview"):
                    with VerticalScroll():
                        with Horizontal(classes="row-2"):
                            yield Static(id="ov-model", classes="col-half")
                            yield Static(id="ov-hw", classes="col-half")
                        yield PlotextPlot(id="plot-ov-tps", classes="plot-box")
                        yield Static(f"{b_sec} {tr('Slots Activos', 'Active Slots')}", classes="section-title")
                        yield DataTable(id="tbl-ov-slots")

                with TabPane(tr("2 Gráficos", "2 Charts"), id="tab-perf"):
                    with VerticalScroll():
                        yield Static(id="perf-kpis")
                        yield PlotextPlot(id="plot-perf-tps", classes="plot-tall")
                        with Horizontal(classes="row-2"):
                            yield PlotextPlot(id="plot-perf-util", classes="plot-half")
                            yield PlotextPlot(id="plot-perf-therm", classes="plot-half")
                        yield Static(f"{b_sec} {tr('Historial de Turnos Detectados', 'Detected Turn History')}", classes="section-title")
                        yield DataTable(id="tbl-turns")

                with TabPane("3 HW & VRAM/RAM/CPU", id="tab-hw"):
                    with VerticalScroll():
                        with Horizontal(classes="row-2"):
                            yield Static(id="hw-detail", classes="col-half")
                            yield Static(id="hw-cores", classes="col-half")
                        yield Static(
                            f"{b_sec} {tr('Buffers del Modelo LLM (qué está en VRAM vs RAM/CPU con nombre)', 'LLM Model Buffers (VRAM vs RAM/CPU breakdown by name)')}",
                            classes="section-title",
                        )
                        yield DataTable(id="tbl-llm-mem")
                        yield Static(
                            f"{b_sec} {tr('Procesos ocupando VRAM y GTT (con nombre)', 'Processes using VRAM & GTT (by name)')}",
                            classes="section-title",
                        )
                        yield DataTable(id="tbl-vram-procs")
                        with Horizontal(classes="row-2"):
                            with Vertical(classes="col-half"):
                                yield Static(f"{b_dot} {tr('Top Procesos en RAM (con nombre)', 'Top RAM Processes (by name)')}", classes="section-title")
                                yield DataTable(id="tbl-ram-procs")
                            with Vertical(classes="col-half"):
                                yield Static(f"{b_dot} {tr('Top Procesos en CPU (con nombre)', 'Top CPU Processes (by name)')}", classes="section-title")
                                yield DataTable(id="tbl-cpu-procs")

                with TabPane("4 Slots & KV", id="tab-slots"):
                    with VerticalScroll():
                        yield Static(id="slots-kv-summary")
                        yield Static(f"{b_sec} {tr('Detalle completo de /slots', 'Full /slots Details')}", classes="section-title")
                        yield DataTable(id="tbl-slots-full")
                        yield Static(f"{b_sec} {tr('Métricas Prometheus de llama-server', 'llama-server Prometheus Metrics')}", classes="section-title")
                        yield DataTable(id="tbl-prom")

                with TabPane("5 Logs", id="tab-logs"):
                    yield RichLog(id="logs-view", highlight=False, markup=True, wrap=True, max_lines=1000)

                with TabPane("6 Config & Bench", id="tab-config"):
                    with VerticalScroll():
                        yield Static(id="cfg-model")
                        yield Static(id="cfg-options")
                        with Horizontal(id="bench-bar"):
                            yield Button(f"{b_dot} {tr('Correr Micro-Benchmark en vivo (tecla b)', 'Run Live Micro-Benchmark (key b)')}", id="btn-bench", variant="success")
                            yield Static(
                                "  " + tr("Listo para medir TTFT, prefill tok/s y gen tok/s", "Ready to measure TTFT, prefill tok/s & gen tok/s"),
                                id="bench-status",
                            )
                        yield DataTable(id="tbl-bench")

            yield Footer()

        def on_mount(self) -> None:
            theme_name, custom_theme = ACTIVE_THEME.build_textual_theme()
            if custom_theme is not None:
                self.register_theme(custom_theme)
            self.theme = theme_name
            self._init_tables()
            self.refresh_data_worker(force_heavy=True)
            self.set_interval(max(0.3, interval), self._tick)
            self.stream_docker_logs()

        def on_unmount(self) -> None:
            self._log_stop.set()
            if self._log_proc is not None:
                try:
                    self._log_proc.terminate()
                except Exception:
                    pass

        def _init_tables(self) -> None:
            t_ov = self.query_one("#tbl-ov-slots", DataTable)
            t_ov.add_columns("Slot", tr("Estado", "State"), tr("Contexto", "Context"), tr("Uso %", "Use %"), "Gen", tr("Detalles", "Details"))

            t_turns = self.query_one("#tbl-turns", DataTable)
            t_turns.add_columns(tr("Hora", "Time"), "Prompt tok", "Gen tok", "Prefill tok/s", "Gen tok/s", tr("Duración", "Duration"))

            t_llm = self.query_one("#tbl-llm-mem", DataTable)
            t_llm.add_columns(tr("Componente LLM", "LLM Component"), tr("Ubicación", "Location"), "Backend", tr("Tamaño", "Size"), tr("Detalle", "Details"))

            t_vp = self.query_one("#tbl-vram-procs", DataTable)
            t_vp.add_columns("PID", tr("Proceso", "Process"), "VRAM", tr("GTT (RAM compartida)", "GTT (Shared RAM)"), tr("Comando", "Command"))

            t_rp = self.query_one("#tbl-ram-procs", DataTable)
            t_rp.add_columns("PID", tr("Proceso", "Process"), "RAM (RSS)", "RAM %", "Threads")

            t_cp = self.query_one("#tbl-cpu-procs", DataTable)
            t_cp.add_columns("PID", tr("Proceso", "Process"), "CPU %", "RAM (RSS)", "Threads")

            t_sf = self.query_one("#tbl-slots-full", DataTable)
            t_sf.add_columns("Slot", tr("Estado", "State"), "Task", "n_past / n_ctx", tr("Uso %", "Use %"), tr("Generados", "Generated"), tr("Restan", "Remain"), "Speculative")

            t_pr = self.query_one("#tbl-prom", DataTable)
            t_pr.add_columns(tr("Métrica Prometheus", "Prometheus Metric"), tr("Valor", "Value"))

            t_bn = self.query_one("#tbl-bench", DataTable)
            t_bn.add_columns(tr("Prueba", "Test"), "Prompt", "Gen", "TTFT", "Prefill tok/s", "Gen tok/s", "Total")

        def action_switch_tab(self, tab_id: str) -> None:
            self.query_one("#tabs", TabbedContent).active = tab_id

        def action_toggle_pause(self) -> None:
            self.paused = not self.paused
            if self.last_snap:
                self.query_one("#banner", Static).update(build_status_banner(collector, self.last_snap, self.paused))

        def action_reset_stats(self) -> None:
            collector.reset_history()
            self.notify(tr("Historial y picos reiniciados", "History and peaks reset"))

        def action_run_bench(self) -> None:
            self.query_one("#tabs", TabbedContent).active = "tab-config"
            if not self.bench_running:
                self.run_bench_worker()

        def on_button_pressed(self, event: Button.Pressed) -> None:
            if event.button.id == "btn-bench" and not self.bench_running:
                self.run_bench_worker()

        def _tick(self) -> None:
            if not self.paused:
                self.refresh_data_worker(force_heavy=False)

        @work(thread=True, exclusive=True, group="collect")
        def refresh_data_worker(self, force_heavy: bool = False) -> None:
            snap = collector.collect(force_heavy=force_heavy)
            self.call_from_thread(self._apply_snapshot, snap)

        @work(thread=True, exclusive=True, group="bench")
        def run_bench_worker(self) -> None:
            self.bench_running = True
            self.call_from_thread(
                lambda: self.query_one("#bench-status", Static).update(
                    f"  {ACTIVE_THEME.bullet} " + tr("Corriendo benchmark (prompt corto + largo)...", "Running benchmark (short + long prompt)...")
                )
            )
            results = run_live_benchmark(collector.base_url)
            self.bench_running = False
            self.call_from_thread(self._apply_bench_results, results)

        @work(thread=True, exclusive=True, group="logs")
        def stream_docker_logs(self) -> None:
            log_widget = self.query_one("#logs-view", RichLog)
            cmd = ["docker", "logs", "-f", "--tail=120", CONTAINER_NAME]
            try:
                proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1)
            except Exception:
                return
            self._log_proc = proc
            if proc.stdout is None:
                return
            for raw_line in proc.stdout:
                if self._log_stop.is_set():
                    break
                ln = raw_line.rstrip("\r\n")
                low = ln.lower()
                if any(k in low for k in ("error", "failed", "oom", "out of memory", "fatal")):
                    styled = f"[bold red]{ln}[/]"
                elif any(k in low for k in ("warn", "throttle")):
                    styled = f"[yellow]{ln}[/]"
                elif any(k in low for k in ("eval time", "tokens per second", "draft", "accepted")):
                    styled = f"[bold bright_green]{ln}[/]"
                elif any(k in low for k in ("buffer size", "offloaded", "kv_cache", "mib")):
                    styled = f"[cyan]{ln}[/]"
                else:
                    styled = f"[dim]{ln}[/]"
                self.call_from_thread(log_widget.write, styled)

        def _apply_bench_results(self, results: list[dict[str, Any]]) -> None:
            tbl = self.query_one("#tbl-bench", DataTable)
            tbl.clear()
            for r in results:
                if r["ok"]:
                    tbl.add_row(
                        r["name"],
                        f"{r['prompt_tok']} tok",
                        f"{r['gen_tok']} tok",
                        f"{r['ttft_ms']:.0f} ms",
                        f"{r['prompt_tps']:.1f}",
                        f"{r['gen_tps']:.1f}",
                        f"{r['elapsed_s']:.2f} s",
                    )
                else:
                    tbl.add_row(r["name"], "-", "-", "-", "-", f"ERR: {r['error'][:30]}", f"{r['elapsed_s']:.1f} s")
            self.query_one("#bench-status", Static).update(f"  {ACTIVE_THEME.bullet} {tr('Benchmark completado.', 'Benchmark completed.')}")

        def _apply_snapshot(self, snap: dict[str, Any]) -> None:
            self.last_snap = snap
            self.query_one("#banner", Static).update(build_status_banner(collector, snap, self.paused))

            model_p = build_model_panel(snap)
            hw_p = build_hw_summary_panel(snap)
            self.query_one("#ov-model", Static).update(model_p)
            self.query_one("#ov-hw", Static).update(hw_p)
            self.query_one("#hw-detail", Static).update(hw_p)
            self.query_one("#hw-cores", Static).update(build_cpu_cores_panel(snap))
            self.query_one("#perf-kpis", Static).update(build_perf_kpi_panel(collector, snap))
            self.query_one("#cfg-model", Static).update(model_p)
            self.query_one("#cfg-options", Static).update(build_config_panel(snap))

            self._update_plots()
            self._update_tables(snap)

        def _update_plots(self) -> None:
            gen = list(collector.hist_gen)
            prompt = list(collector.hist_prompt)
            xs = list(range(len(gen)))

            # Overview plot: gen tok/s
            p_ov = self.query_one("#plot-ov-tps", PlotextPlot)
            plt = p_ov.plt
            plt.clear_data()
            plt.title(f"{ACTIVE_THEME.section_bullet} {tr('Velocidad en Vivo (Gen tok/s)', 'Live Speed (Gen tok/s)')}")
            plt.ylabel("tok/s")
            if xs:
                plt.plot(xs, gen, label="Gen tok/s", color=ACTIVE_THEME.plot_color("green"))
            p_ov.refresh()

            # Tab 2: Perf plot (Gen + Prompt + Moving average)
            p_tps = self.query_one("#plot-perf-tps", PlotextPlot)
            plt2 = p_tps.plt
            plt2.clear_data()
            plt2.title(f"{ACTIVE_THEME.section_bullet} {tr('Throughput en el Tiempo (Gen vs Media Móvil)', 'Throughput Over Time (Gen vs Moving Avg)')}")
            plt2.ylabel("tok/s")
            if xs:
                ma = [sum(gen[max(0, i - 5) : i + 1]) / min(i + 1, 6) for i in range(len(gen))]
                plt2.plot(xs, gen, label="Gen tok/s", color=ACTIVE_THEME.plot_color("green"))
                plt2.plot(xs, ma, label=tr("Media móvil", "Moving avg"), color=ACTIVE_THEME.plot_color("cyan"))
                if max(prompt, default=0.0) > 0:
                    # Plot prompt throughput directly alongside generation throughput
                    plt2.plot(xs, prompt, label="Prompt tok/s", color=ACTIVE_THEME.plot_color("yellow"))
            p_tps.refresh()

            # Tab 2: GPU / VRAM / CPU % utilization
            p_u = self.query_one("#plot-perf-util", PlotextPlot)
            plt3 = p_u.plt
            plt3.clear_data()
            plt3.title(f"{ACTIVE_THEME.section_bullet} {tr('Utilización GPU / VRAM / CPU (%)', 'GPU / VRAM / CPU Utilization (%)')}")
            plt3.ylabel("%")
            plt3.ylim(0, 100)
            if xs:
                plt3.plot(xs, list(collector.hist_gpu_busy), label="GPU %", color=ACTIVE_THEME.plot_color("magenta"))
                plt3.plot(xs, list(collector.hist_vram_pct), label="VRAM %", color=ACTIVE_THEME.plot_color("yellow"))
                plt3.plot(xs, list(collector.hist_cpu_pct), label="CPU %", color=ACTIVE_THEME.plot_color("cyan"))
            p_u.refresh()

            # Tab 2: Temp & Power
            p_t = self.query_one("#plot-perf-therm", PlotextPlot)
            plt4 = p_t.plt
            plt4.clear_data()
            plt4.title(f"{ACTIVE_THEME.section_bullet} {tr('Temperatura GPU (°C) & Consumo (W)', 'GPU Temperature (°C) & Power (W)')}")
            if xs:
                plt4.plot(xs, list(collector.hist_temp), label="Temp °C", color=ACTIVE_THEME.plot_color("red"))
                plt4.plot(xs, list(collector.hist_power), label="Power W", color=ACTIVE_THEME.plot_color("yellow"))
            p_t.refresh()

        def _update_tables(self, snap: dict[str, Any]) -> None:
            slots = snap["slots"]
            t_ov = self.query_one("#tbl-ov-slots", DataTable)
            t_sf = self.query_one("#tbl-slots-full", DataTable)
            t_ov.clear()
            t_sf.clear()
            if not slots:
                t_ov.add_row("-", tr("Sin datos", "No data"), tr("Esperando /slots...", "Waiting for /slots..."), "-", "-", "-")
                t_sf.add_row("-", tr("Sin datos", "No data"), "-", "-", "-", "-", "-", "-")
            else:
                for s in slots[:12]:
                    if not isinstance(s, dict):
                        continue
                    sid = str(s.get("id", 0))
                    is_proc = bool(s.get("is_processing"))
                    n_ctx = int(s.get("n_ctx") or 0)
                    nt = s.get("next_token")
                    nt0 = nt[0] if isinstance(nt, list) and nt else (nt if isinstance(nt, dict) else {})
                    n_dec = int(nt0.get("n_decoded") or s.get("n_decoded") or 0)
                    n_rem = nt0.get("n_remain")
                    n_past = int(s.get("n_past") or s.get("n_cache") or 0)
                    if n_past == 0 and n_dec > 0:
                        n_past = n_dec
                    pct = (n_past / n_ctx * 100.0) if n_ctx > 0 else 0.0
                    st_lbl = (
                        f"{ACTIVE_THEME.bullet} " + (tr("ACTIVO", "ACTIVE") if n_dec > 0 else "PREFILL")
                        if is_proc
                        else f"{ACTIVE_THEME.sub_bullet} IDLE"
                    )
                    task_s = f"#{s['id_task']}" if s.get("id_task") is not None and int(s.get("id_task")) >= 0 else "-"
                    rem_s = str(n_rem) if n_rem is not None and int(n_rem) >= 0 else "-"
                    spec_s = "on" if s.get("speculative") else "off"
                    det = f"task={task_s} · spec={spec_s}"
                    t_ov.add_row(sid, st_lbl, f"{fmt_int(n_past)}/{fmt_int(n_ctx)}", f"{pct:.1f}%", f"{fmt_int(n_dec)}", det)
                    t_sf.add_row(sid, st_lbl, task_s, f"{fmt_int(n_past)} / {fmt_int(n_ctx)}", f"{pct:.1f}%", f"{fmt_int(n_dec)}", rem_s, spec_s)

            # Turn history table
            t_turns = self.query_one("#tbl-turns", DataTable)
            t_turns.clear()
            for turn in collector.turn_history:
                t_turns.add_row(
                    turn["time"],
                    fmt_int(turn["p_tok"]),
                    fmt_int(turn["g_tok"]),
                    f"{turn['p_tps']:.1f}",
                    f"{turn['g_tps']:.1f}",
                    f"{turn['dur']:.1f}s",
                )

            # LLM buffer breakdown across VRAM vs RAM/CPU
            br = snap["llm_breakdown"]
            t_llm = self.query_one("#tbl-llm-mem", DataTable)
            t_llm.clear()
            if br.get("items"):
                for it in br["items"]:
                    t_llm.add_row(it["component"], it["location"], it["backend"], fmt_mib(it["mib"]), it["detail"])
                draft_cap = ""
                if br.get("draft_total_layers") is not None:
                    draft_cap = f" · MTP {br.get('draft_offloaded_layers', '?')}/{br.get('draft_total_layers', '?')}"
                t_llm.add_row(
                    "TOTAL LLM (VRAM / RAM)",
                    tr("Resumen", "Summary"),
                    f"{tr('capas', 'layers')} {br.get('offloaded_layers', '?')}/{br.get('total_layers', '?')}{draft_cap}",
                    f"VRAM {fmt_mib(br['vram_total_mib'])} | RAM {fmt_mib(br['ram_total_mib'])}",
                    tr("Calculado desde logs de arranque", "Computed from startup logs"),
                )
            else:
                t_llm.add_row("-", tr("Sin datos de arranque", "No startup data"), "-", "-", tr("Esperando logs de IA-Local", "Waiting for IA-Local logs"))

            # Named VRAM / GTT processes
            t_vp = self.query_one("#tbl-vram-procs", DataTable)
            t_vp.clear()
            if snap["vram_procs"]:
                for p in snap["vram_procs"]:
                    t_vp.add_row(str(p["pid"]), p["name"], fmt_mib(p["vram_mib"]), fmt_mib(p["gtt_mib"]), p["cmd"])
            else:
                t_vp.add_row("-", tr("Sin procesos detectados", "No processes detected"), "-", "-", tr("Requiere DRM fdinfo (AMD/Intel) o nvidia-smi", "Requires DRM fdinfo (AMD/Intel) or nvidia-smi"))

            # Top named RAM processes
            t_rp = self.query_one("#tbl-ram-procs", DataTable)
            t_rp.clear()
            for p in snap["top_ram_procs"]:
                t_rp.add_row(str(p["pid"]), p["name"], fmt_mib(p["rss_mib"]), f"{p['ram_pct']:.1f}%", str(p["threads"]))

            # Top named CPU processes
            t_cp = self.query_one("#tbl-cpu-procs", DataTable)
            t_cp.clear()
            for p in snap["top_cpu_procs"]:
                t_cp.add_row(str(p["pid"]), p["name"], f"{p['cpu_pct']:.1f}%", fmt_mib(p["rss_mib"]), str(p["threads"]))

            # KV Summary + Prometheus metrics in Tab 4
            m = snap["metrics"]
            kv_pct = m.get("llamacpp:kv_cache_usage_ratio", 0.0) * 100.0
            kv_tok = int(m.get("llamacpp:kv_cache_tokens", 0))
            kv_line = Text()
            kv_line.append(tr("KV Cache Global: ", "Global KV Cache: "), style=f"bold {ACTIVE_THEME.cyan}")
            kv_line.append_text(make_bar(kv_pct, 36))
            kv_line.append(f"  {kv_pct:.1f}% ({fmt_int(kv_tok)} {tr('tokens en KV', 'tokens in KV')})", style=color_for_pct(kv_pct))
            self.query_one("#slots-kv-summary", Static).update(
                Panel(kv_line, title=f"{ACTIVE_THEME.section_bullet} {tr('Estado del KV Cache', 'KV Cache Status')}", box=box.ROUNDED, border_style=ACTIVE_THEME.cyan)
            )

            t_pr = self.query_one("#tbl-prom", DataTable)
            t_pr.clear()
            for k in sorted(m.keys()):
                t_pr.add_row(k, f"{m[k]:.4g}")

    LLMMetricsApp().run()
    return 0


def parse_args() -> argparse.Namespace:
    default_state = SCRIPT_DIR / ".last_state.toml"
    state = parse_state_file(default_state)
    default_port = int(state.get("LAST_PORT") or os.environ.get("PORT", "8081"))

    p = argparse.ArgumentParser(
        description=tr(
            "Monitor gráfico Textual + plotext y benchmark para llama-server.",
            "Interactive Textual + plotext TUI monitor and benchmark for llama-server.",
        )
    )
    p.add_argument("--url", default=None, help=tr("URL base del servidor (ej: http://127.0.0.1:8081)", "Server base URL (e.g. http://127.0.0.1:8081)"))
    p.add_argument("-p", "--port", type=int, default=default_port, help=tr("Puerto local de llama-server", "Local llama-server port"))
    p.add_argument("-i", "--interval", type=float, default=0.8, help=tr("Intervalo de refresco en segundos (default: 0.8)", "Refresh interval in seconds (default: 0.8)"))
    p.add_argument("--models-dir", default=os.environ.get("MODELS_DIR", str(_resolve_llama_dir() / "models")))
    p.add_argument("--state-file", default=str(default_state))
    p.add_argument("--theme", default=None, help=tr("Tema TOML a aplicar (por defecto usa el tema activo de llama-ctl)", "TOML theme to apply (follows active llama-ctl theme by default)"))
    p.add_argument("--lang", default=None, choices=["es", "en"], help=tr("Idioma de la interfaz (por defecto sigue llama-ctl)", "Interface language (follows llama-ctl by default)"))
    p.add_argument("--once", action="store_true", help=tr("Muestra un único snapshot en consola y sale", "Print a single console snapshot and exit"))
    p.add_argument("--bench", action="store_true", help=tr("Corre un micro-benchmark HTTP en vivo y sale", "Run a live HTTP micro-benchmark and exit"))
    return p.parse_args()


def main() -> int:
    global ACTIVE_THEME, ACTIVE_LANG
    args = parse_args()
    if args.lang:
        ACTIVE_LANG = detect_lang(args.lang)
    ACTIVE_THEME = load_monitor_theme(args.theme)
    base_url = args.url or f"http://127.0.0.1:{args.port}"

    if args.bench:
        return print_cli_benchmark(base_url)

    collector = MetricsCollector(
        base_url=base_url,
        models_dir=Path(args.models_dir).expanduser(),
        state_file=Path(args.state_file).expanduser(),
    )

    if args.once:
        console = Console()
        snap = collector.collect(force_heavy=True)
        console.print(build_status_banner(collector, snap))
        console.print(build_model_panel(snap))
        console.print(build_hw_summary_panel(snap))
        console.print(build_config_panel(snap))
        return 0

    return run_textual_app(collector, args.interval)


if __name__ == "__main__":
    sys.exit(main())
