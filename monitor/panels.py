"""Reusable Rich panels shared by the Textual tabs and `--once` output."""

from __future__ import annotations

import time
from pathlib import Path
from typing import Any

from rich import box
from rich.panel import Panel
from rich.table import Table
from rich.text import Text

from . import formatting, theme
from .collector import MetricsCollector


def build_status_banner(collector: MetricsCollector, snap: dict[str, Any], paused: bool = False) -> Panel:
    act = snap["activity"]
    b_dot = theme.ACTIVE_THEME.bullet
    b_sec = theme.ACTIVE_THEME.section_bullet
    badges = {
        "GENERATING": (f"{b_dot} " + theme.tr("GENERANDO", "GENERATING"), f"bold black on {theme.ACTIVE_THEME.green}"),
        "PREFILL": (f"{b_dot} PREFILL", f"bold black on {theme.ACTIVE_THEME.yellow}"),
        "IDLE": (f"{b_dot} IDLE", f"bold {theme.ACTIVE_THEME.green}"),
        "LOADING": (f"{b_dot} " + theme.tr("CARGANDO", "LOADING"), f"bold black on {theme.ACTIVE_THEME.cyan}"),
        "OFFLINE": (f"{b_dot} OFFLINE", f"bold white on {theme.ACTIVE_THEME.red}"),
    }
    badge_txt, badge_style = badges.get(act, (f"{b_dot} " + theme.tr("DESCONOCIDO", "UNKNOWN"), f"bold {theme.ACTIVE_THEME.white}"))
    state = snap["state"]
    mode = "Router" if state.get("LAST_ROUTER_MODE") == "true" else "Single"
    backend = (state.get("LAST_BACKEND") or "gpu").upper()

    t = Text()
    t.append(f" {b_sec} LLAMA.CPP LIVE MONITOR ", style=f"bold {theme.ACTIVE_THEME.cyan}")
    t.append("│ ", style=theme.ACTIVE_THEME.muted)
    t.append(f" {badge_txt} ", style=badge_style)
    if paused:
        t.append(f" {b_dot} " + theme.tr("PAUSADO", "PAUSED") + " ", style=f"bold black on {theme.ACTIVE_THEME.yellow}")
    t.append(" │ ", style=theme.ACTIVE_THEME.muted)
    t.append(f"{collector.base_url}", style=f"bold {theme.ACTIVE_THEME.white}")
    t.append(f"  [{backend} · {mode} · {theme.ACTIVE_THEME.name}]", style=theme.ACTIVE_THEME.magenta)
    t.append("  │  ", style=theme.ACTIVE_THEME.muted)
    t.append(f"GEN {collector.live_gen_tps:.1f} tok/s", style=formatting.color_for_tps(collector.live_gen_tps))
    t.append(" · ", style=theme.ACTIVE_THEME.muted)
    t.append(f"{theme.tr('PICO', 'PEAK')} {collector.peak_gen_tps:.1f}", style=theme.ACTIVE_THEME.green)
    t.append("  │  ", style=theme.ACTIVE_THEME.muted)
    t.append(time.strftime("%H:%M:%S"), style=theme.ACTIVE_THEME.cyan)
    return Panel(t, box=box.ROUNDED, border_style=theme.ACTIVE_THEME.cyan, padding=(0, 1))


def build_model_panel(snap: dict[str, Any]) -> Panel:
    gguf = snap["gguf"]
    props = snap["props"]
    state = snap["state"]
    br = snap["llm_breakdown"]

    model_name = gguf.get("name") or state.get("LAST_MODEL_FILE") or theme.tr("Sin detectar", "Not detected")
    if state.get("LAST_ROUTER_MODE") == "true" and not props.get("model_path"):
        model_name = theme.tr("Modo Router (carga bajo demanda)", "Router Mode (load on demand)")

    layers = gguf.get("layers", 0)
    experts = gguf.get("experts", 0)
    experts_used = gguf.get("experts_used", 0)
    dgs = props.get("default_generation_settings") or {}
    active_ctx = dgs.get("n_ctx") or state.get("LAST_CTX_SIZE") or "-"

    tbl = Table.grid(padding=(0, 1), expand=True)
    tbl.add_column(style=f"bold {theme.ACTIVE_THEME.cyan}", width=15, no_wrap=True)
    tbl.add_column(style=theme.ACTIVE_THEME.white, overflow="ellipsis")

    tbl.add_row(theme.tr("Modelo:", "Model:"), Text(str(model_name), style=f"bold {theme.ACTIVE_THEME.white}"))
    arch_str = f"{gguf.get('arch', '-')} ({gguf.get('size_label', '-')}) · [bold {theme.ACTIVE_THEME.yellow}]{gguf.get('quant', '-')}[/]"
    tbl.add_row(theme.tr("Arquitectura:", "Architecture:"), arch_str)

    size_gb = gguf.get("size_gb", 0.0)
    shards = gguf.get("shards", 1)
    size_str = f"[bold {theme.ACTIVE_THEME.green}]{size_gb:.2f} GB[/]" if size_gb > 0 else "-"
    if shards > 1:
        size_str += f" [dim]({shards} shards)[/]"
    tbl.add_row(theme.tr("Peso disco:", "Disk size:"), size_str)

    if br.get("offloaded_layers") is not None:
        off_l = br["offloaded_layers"]
        tot_l = br["total_layers"]
        layers_str = f"[bold {theme.ACTIVE_THEME.green}]{off_l}/{tot_l} {theme.tr('en VRAM', 'in VRAM')}[/]"
    else:
        layers_str = f"[bold {theme.ACTIVE_THEME.magenta}]{layers}[/] {theme.tr('bloques', 'blocks')}" if layers else f"[dim]{theme.tr('desconocido', 'unknown')}[/]"
    if experts > 0:
        layers_str += f" · [bold {theme.ACTIVE_THEME.yellow}]MoE {experts} exp ({experts_used} act)[/]"
    tbl.add_row(theme.tr("Capas / MoE:", "Layers / MoE:"), layers_str)

    ctx_str = f"[bold {theme.ACTIVE_THEME.cyan}]{active_ctx}[/]"
    if gguf.get("ctx_train"):
        ctx_str += f" [dim]({theme.tr('nativo', 'native')}: {formatting.fmt_int(gguf['ctx_train'])})[/]"
    tbl.add_row(theme.tr("Contexto:", "Context:"), ctx_str)

    if br.get("available"):
        tbl.add_row(
            theme.tr("LLM en Mem:", "LLM Memory:"),
            f"[bold {theme.ACTIVE_THEME.green}]VRAM {formatting.fmt_mib(br['vram_total_mib'])}[/] · [bold {theme.ACTIVE_THEME.yellow}]RAM {formatting.fmt_mib(br['ram_total_mib'])}[/]",
        )

    extras = []
    if state.get("LAST_MMPROJ_FILE"):
        extras.append(f"[{theme.ACTIVE_THEME.green}]{theme.tr('Visión', 'Vision')}[/]: {Path(state['LAST_MMPROJ_FILE']).name}")
    if state.get("LAST_MTP_FILE"):
        extras.append(f"[{theme.ACTIVE_THEME.yellow}]MTP[/]: {Path(state['LAST_MTP_FILE']).name}")
    elif state.get("LAST_SPEC_TYPE") and state.get("LAST_SPEC_TYPE") != "none":
        extras.append(f"[{theme.ACTIVE_THEME.yellow}]Spec[/]: {state['LAST_SPEC_TYPE']}")
    tbl.add_row(theme.tr("Módulos:", "Modules:"), " · ".join(extras) if extras else f"[dim]{theme.tr('Solo texto', 'Text only')}[/]")
    return Panel(tbl, title=f"{theme.ACTIVE_THEME.section_bullet} {theme.tr('Modelo y Distribución', 'Model & Placement')}", box=box.ROUNDED, border_style=theme.ACTIVE_THEME.magenta)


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

    tbl.add_row("KV Cache:", formatting.make_bar(kv_pct, 14), f"[{formatting.color_for_pct(kv_pct)}]{kv_pct:6.2f}%[/] ({formatting.fmt_int(kv_tok)} tok)")

    if gpu["available"] and gpu["vram_total_gb"] > 0:
        v_pct = (gpu["vram_used_mib"] / gpu["vram_total_mib"] * 100.0) if gpu.get("vram_total_mib") else (gpu["vram_used_gb"] / gpu["vram_total_gb"] * 100.0)
        v_used_m = gpu.get("vram_used_mib") or int(round(gpu["vram_used_gb"] * 1024))
        v_tot_m = gpu.get("vram_total_mib") or int(round(gpu["vram_total_gb"] * 1024))
        extra = f"{v_used_m}/{v_tot_m} MiB"
        if gpu["busy_pct"] is not None:
            extra += f" · GPU {gpu['busy_pct']:.0f}%"
        tbl.add_row("VRAM GPU:", formatting.make_bar(v_pct, 14), f"[{formatting.color_for_pct(v_pct)}]{v_pct:6.2f}%[/] {extra}")

        if gpu["gtt_total_gb"] > 0:
            g_pct = (gpu["gtt_used_mib"] / gpu["gtt_total_mib"] * 100.0) if gpu.get("gtt_total_mib") else (gpu["gtt_used_gb"] / gpu["gtt_total_gb"] * 100.0)
            g_used_m = gpu.get("gtt_used_mib") or int(round(gpu["gtt_used_gb"] * 1024))
            g_tot_m = gpu.get("gtt_total_mib") or int(round(gpu["gtt_total_gb"] * 1024))
            tbl.add_row(
                "GTT (RAM):",
                formatting.make_bar(g_pct, 14),
                f"[{formatting.color_for_pct(g_pct)}]{g_pct:6.2f}%[/] {g_used_m}/{g_tot_m} MiB",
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
        tbl.add_row(theme.tr("Sensores:", "Sensors:"), Text(""), " · ".join(sp))
    else:
        tbl.add_row("VRAM GPU:", Text("─" * 14, style=theme.ACTIVE_THEME.muted), f"[dim]{theme.tr('No detectada', 'Not detected')}[/]")

    ram_pct = sys_info["ram_pct"]
    tbl.add_row(
        "RAM Host:",
        formatting.make_bar(ram_pct, 14),
        f"[{formatting.color_for_pct(ram_pct)}]{ram_pct:6.2f}%[/] {sys_info['ram_used_gb']:.2f}/{sys_info['ram_total_gb']:.2f} GB",
    )
    cpu_pct = sys_info["cpu_pct"]
    c_str = f"{sys_info['cores_phys']}c/{sys_info['cores_log']}t" if sys_info["cores_phys"] else ""
    if sys_info.get("cpu_freq_mhz"):
        c_str += f" @ {sys_info['cpu_freq_mhz'] / 1000:.2f} GHz"
    tbl.add_row("CPU Host:", formatting.make_bar(cpu_pct, 14), f"[{formatting.color_for_pct(cpu_pct)}]{cpu_pct:6.2f}%[/] [dim]{c_str}[/]")
    if sys_info["swap_total_gb"] > 0 or sys_info["disk_r_mbs"] > 0.1 or sys_info["disk_w_mbs"] > 0.1:
        tbl.add_row(
            "Swap/IO:",
            Text(""),
            f"Swap {sys_info['swap_used_gb']:.1f}/{sys_info['swap_total_gb']:.1f} GB · Disk R {sys_info['disk_r_mbs']:.1f} / W {sys_info['disk_w_mbs']:.1f} MB/s",
        )
    return Panel(tbl, title=f"{theme.ACTIVE_THEME.section_bullet} {theme.tr('Memoria y Sensores', 'Memory & Sensors')}", box=box.ROUNDED, border_style=theme.ACTIVE_THEME.yellow)


def build_cpu_cores_panel(snap: dict[str, Any]) -> Panel:
    per_cpu = snap["sys"].get("per_cpu") or []
    if not per_cpu:
        return Panel(
            f"[dim]{theme.tr('psutil no disponible para métricas por núcleo.', 'psutil unavailable for per-core metrics.')}[/]",
            title=f"{theme.ACTIVE_THEME.section_bullet} {theme.tr('CPU por Núcleo', 'Per-Core CPU')}",
            box=box.ROUNDED,
            border_style=theme.ACTIVE_THEME.cyan,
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
                cell.append(f"C{idx:02d} ", style=f"bold {theme.ACTIVE_THEME.cyan}")
                cell.append_text(formatting.make_bar(pct, 10))
                cell.append(f" {pct:4.0f}%", style=formatting.color_for_pct(pct))
                row_cells.append(cell)
            else:
                row_cells.append(Text(""))
        tbl.add_row(*row_cells)
    return Panel(
        tbl,
        title=f"{theme.ACTIVE_THEME.section_bullet} {theme.tr(f'Uso por Núcleo de CPU ({len(per_cpu)} hilos)', f'CPU Per-Core Usage ({len(per_cpu)} threads)')}",
        box=box.ROUNDED,
        border_style=theme.ACTIVE_THEME.cyan,
    )


def build_config_panel(snap: dict[str, Any]) -> Panel:
    st = snap["state"]
    tbl = Table.grid(padding=(0, 2), expand=True)
    tbl.add_column(style=f"bold {theme.ACTIVE_THEME.blue}", width=18, no_wrap=True)
    tbl.add_column(style=theme.ACTIVE_THEME.white)
    tbl.add_column(style=f"bold {theme.ACTIVE_THEME.blue}", width=18, no_wrap=True)
    tbl.add_column(style=theme.ACTIVE_THEME.white)

    pairs = [
        (theme.tr("Backend / Puerto", "Backend / Port"), f"{st.get('LAST_BACKEND', '-')} : {st.get('LAST_PORT', '-')}", "GPU Layers (-ngl)", st.get("LAST_NGL", "-")),
        (theme.tr("Contexto (-c)", "Context (-c)"), st.get("LAST_CTX_SIZE", "-"), "KV Cache (K/V)", f"{st.get('LAST_KV_K', '-')}/{st.get('LAST_KV_V', '-')}"),
        ("Flash Attention", st.get("LAST_FLASH_ATTN", "-"), "SWA Full / KV GPU", f"swa={st.get('LAST_SWA_FULL', 'auto')} · kv_gpu={st.get('LAST_KV_OFFLOAD', 'on')}"),
        ("Batch / Ubatch", f"{st.get('LAST_BATCH', '-')} / {st.get('LAST_UBATCH', '-')}", "Load Mode (-lm)", st.get("LAST_LOAD_MODE", "-")),
        ("Threads (g/b)", f"{st.get('LAST_THREADS', '-')} / {st.get('LAST_THREADS_BATCH', '-')}", "Poll / Prio / Pin", f"poll={st.get('LAST_POLL', 'auto')} · prio={st.get('LAST_PRIO', 'auto')} · strict={st.get('LAST_CPU_STRICT', 'off')}"),
        ("MoE Offload", f"cpu-moe={st.get('LAST_CPU_MOE', 'off')} · ncmoe={st.get('LAST_N_CPU_MOE', '0')} · cache={st.get('LAST_MOE_CACHE_MIB', '0')} MiB", "Speculative / MTP", f"{st.get('LAST_SPEC_TYPE', 'none')} · ngld={st.get('LAST_MTP_NGL', '-')} · n={st.get('LAST_MTP_N_MIN', 'auto')}..{st.get('LAST_MTP_N_MAX', '-')} · p={st.get('LAST_MTP_P_MIN', 'auto')}"),
        ("Prompt Cache", f"reuse={st.get('LAST_CACHE_REUSE', '-')} tok · RAM={st.get('LAST_CACHE_RAM', '-')} MiB", "Slots / Auto-Fit", f"np={st.get('LAST_PARALLEL', '1')} · fit={st.get('LAST_FIT', 'on')} ({st.get('LAST_FIT_TARGET', '-')} MiB)"),
        ("ROCm Tuning", f"graphs={st.get('LAST_HIP_GRAPHS', 'auto')} · blasLt={st.get('LAST_HIPBLASLT', 'auto')} · sdma={st.get('LAST_HSA_SDMA', 'auto')}", "Vulkan Tuning", f"host={st.get('LAST_VK_HOST_MEM', 'auto')} · coopmat={st.get('LAST_VK_COOPMAT', 'auto')}"),
        ("Think / Sampling", f"think={st.get('LAST_THINK', '-')} · T={st.get('LAST_TEMP', 'auto')} P={st.get('LAST_TOP_P', 'auto')}", "Extra CLI Args", st.get("LAST_EXTRA_ARGS") or theme.tr("ninguno", "none")),
    ]
    for a, b, c, d in pairs:
        tbl.add_row(a, b, c, d)
    return Panel(tbl, title=f"{theme.ACTIVE_THEME.section_bullet} {theme.tr('Configuración Activa del Servidor', 'Active Server Configuration')}", box=box.ROUNDED, border_style=theme.ACTIVE_THEME.blue)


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
    t.append(theme.tr("GEN VIVO: ", "LIVE GEN: "), style=f"bold {theme.ACTIVE_THEME.white}")
    t.append(f"{collector.live_gen_tps:5.1f} tok/s", style=formatting.color_for_tps(collector.live_gen_tps))
    t.append(theme.tr("  │  PROMPT VIVO: ", "  │  LIVE PROMPT: "), style=f"bold {theme.ACTIVE_THEME.white}")
    t.append(f"{collector.live_prompt_tps:6.1f} tok/s", style=f"bold {theme.ACTIVE_THEME.yellow}" if collector.live_prompt_tps > 0 else "dim")
    t.append(theme.tr("  │  PROM GEN: ", "  │  AVG GEN: "), style=f"bold {theme.ACTIVE_THEME.white}")
    t.append(f"{avg_gen:5.1f} tok/s", style=theme.ACTIVE_THEME.cyan)
    t.append(theme.tr("  │  PICO: ", "  │  PEAK: "), style=f"bold {theme.ACTIVE_THEME.white}")
    t.append(f"{collector.peak_gen_tps:5.1f} tok/s", style=f"bold {theme.ACTIVE_THEME.green}")
    t.append(theme.tr("  │  EFICIENCIA: ", "  │  EFFICIENCY: "), style=f"bold {theme.ACTIVE_THEME.white}")
    t.append(f"{eff:.2f} tok/s/W" if eff > 0 else "-", style=theme.ACTIVE_THEME.magenta)
    t.append(f"  │  {theme.tr('TOTALES', 'TOTALS')}: {formatting.fmt_int(prompt_tok)} in / {formatting.fmt_int(pred_tok)} out", style="dim")
    return Panel(t, title=f"{theme.ACTIVE_THEME.section_bullet} {theme.tr('KPIs de Inferencia', 'Inference KPIs')}", box=box.ROUNDED, border_style=theme.ACTIVE_THEME.green)
