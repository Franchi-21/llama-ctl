"""llama-server log parsing for exact VRAM/RAM buffer breakdown."""

from __future__ import annotations

import re
from typing import Any

from . import parsers, theme
from .constants import CONTAINER_NAME


def parse_llm_memory_breakdown(container_name: str = CONTAINER_NAME) -> dict[str, Any]:
    """Parse llama-server logs to list exactly which buffers/layers reside in VRAM vs RAM/CPU."""
    raw = parsers.run_docker_cmd(["logs", "--tail=1500", container_name], timeout=2.5)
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
                comp = theme.tr("MTP Draft (Pesos)", "MTP Draft (Weights)")
                det = theme.tr("Pesos del modelo draft MTP", "MTP draft model weights")
            else:
                saw_main_tensors = True
                comp = theme.tr("Modelo Principal (Pesos)", "Main Model (Weights)")
                det = theme.tr("Capas / pesos del modelo", "Model layers / weights")
                if "REPACK" in dev.upper():
                    det = theme.tr("Pesos repaqueados AVX/CPU (MoE o capas CPU)", "AVX/CPU repacked weights (MoE or CPU layers)")
                elif "MAPPED" in dev.upper():
                    det = theme.tr("Expertos MoE / capas mapeadas en RAM", "MoE experts / RAM-mapped layers")
            _add_item(comp, dev, float(mib_s), det)
            continue

        m = re_moe_cache.search(ln)
        if m:
            _add_item(
                theme.tr("Caché MoE (--moe-cache)", "MoE Cache (--moe-cache)"),
                m.group(1),
                float(m.group(2)),
                theme.tr("Caché caliente de expertos en VRAM", "Hot expert cache in VRAM"),
            )
            continue

        m = re_hnextn_buf.search(ln)
        if m:
            _add_item(
                "MTP Hidden State (h_nextn)",
                m.group(1),
                float(m.group(2)),
                theme.tr("Buffer de enlace target → draft MTP", "Target → MTP draft link buffer"),
            )
            continue

        m = re_rs_buf.search(ln)
        if m:
            comp = theme.tr("MTP Draft (Estado RS)", "MTP Draft (RS State)") if phase == "draft" else theme.tr("Estado Recurrente (RS/SSM)", "Recurrent State (RS/SSM)")
            _add_item(comp, m.group(1), float(m.group(2)), theme.tr("Memoria de capas recurrentes", "Recurrent layer memory"))
            continue

        m = re_kv_buf.search(ln)
        if m:
            comp = "MTP Draft (KV Cache)" if phase == "draft" else theme.tr("KV Cache (Atención + Indexer)", "KV Cache (Attention + Indexer)")
            _add_item(comp, m.group(1), float(m.group(2)), theme.tr("Memoria de contexto activo", "Active context memory"))
            continue

        m = re_rot_buf.search(ln)
        if m:
            _add_item("Rotation Buffer", m.group(1), float(m.group(2)), theme.tr("Rotación de atención", "Attention rotation"))
            continue

        m = re_clip_buf.search(ln)
        if m:
            _add_item(
                theme.tr("Visión (mmproj/mtmd)", "Vision (mmproj/mtmd)"),
                m.group(1),
                float(m.group(2)),
                theme.tr("Proyector multimodal (compute/pesos)", "Multimodal projector (compute/weights)"),
            )
            continue

        m = re_comp_buf.search(ln)
        if m:
            comp = "MTP Draft (Compute)" if phase == "draft" else "Compute Buffer"
            dedupe = f"compute|{m.group(1)}|{m.group(2)}"
            _add_item(comp, m.group(1), float(m.group(2)), theme.tr("Scratchpad de grafos/batch", "Graph/batch scratchpad"), dedupe_line=dedupe)
            continue

        m = re_out_buf.search(ln)
        if m:
            comp = "MTP Draft (Output)" if phase == "draft" else "Output Logits"
            _add_item(comp, m.group(1), float(m.group(2)), theme.tr("Buffer de logits de salida", "Output logits buffer"))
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
