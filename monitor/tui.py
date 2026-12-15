"""Textual + textual-plotext interactive TUI application."""

from __future__ import annotations

import subprocess
import sys
import threading
from typing import Any

from rich import box
from rich.panel import Panel
from rich.text import Text

from . import benchmark, constants, formatting, panels, theme
from .collector import MetricsCollector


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
            f"{theme.ACTIVE_THEME.bullet} "
            + theme.tr(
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
            Binding("1", "switch_tab('tab-overview')", theme.tr("1 Resumen", "1 Overview"), show=True),
            Binding("2", "switch_tab('tab-perf')", theme.tr("2 Gráficos", "2 Charts"), show=True),
            Binding("3", "switch_tab('tab-hw')", "3 HW/VRAM/RAM", show=True),
            Binding("4", "switch_tab('tab-slots')", "4 Slots/KV", show=True),
            Binding("5", "switch_tab('tab-logs')", "5 Logs", show=True),
            Binding("6", "switch_tab('tab-config')", "6 Config/Bench", show=True),
            Binding("p", "toggle_pause", theme.tr("Pausar", "Pause"), show=True),
            Binding("r", "reset_stats", "Reset", show=True),
            Binding("b", "run_bench", "Bench", show=True),
            Binding("q", "quit", theme.tr("Salir", "Quit"), show=True),
        ]

        def __init__(self) -> None:
            super().__init__()
            self.paused = False
            self.bench_running = False
            self._log_stop = threading.Event()
            self._log_proc: subprocess.Popen[str] | None = None
            self.last_snap: dict[str, Any] | None = None

        def compose(self) -> ComposeResult:
            b_sec = theme.ACTIVE_THEME.section_bullet
            b_dot = theme.ACTIVE_THEME.bullet
            yield Static(id="banner")
            with TabbedContent(initial="tab-overview", id="tabs"):
                with TabPane(theme.tr("1 Resumen", "1 Overview"), id="tab-overview"):
                    with VerticalScroll():
                        with Horizontal(classes="row-2"):
                            yield Static(id="ov-model", classes="col-half")
                            yield Static(id="ov-hw", classes="col-half")
                        yield PlotextPlot(id="plot-ov-tps", classes="plot-box")
                        yield Static(f"{b_sec} {theme.tr('Slots Activos', 'Active Slots')}", classes="section-title")
                        yield DataTable(id="tbl-ov-slots")

                with TabPane(theme.tr("2 Gráficos", "2 Charts"), id="tab-perf"):
                    with VerticalScroll():
                        yield Static(id="perf-kpis")
                        yield PlotextPlot(id="plot-perf-tps", classes="plot-tall")
                        with Horizontal(classes="row-2"):
                            yield PlotextPlot(id="plot-perf-util", classes="plot-half")
                            yield PlotextPlot(id="plot-perf-therm", classes="plot-half")
                        yield Static(f"{b_sec} {theme.tr('Historial de Turnos Detectados', 'Detected Turn History')}", classes="section-title")
                        yield DataTable(id="tbl-turns")

                with TabPane("3 HW & VRAM/RAM/CPU", id="tab-hw"):
                    with VerticalScroll():
                        with Horizontal(classes="row-2"):
                            yield Static(id="hw-detail", classes="col-half")
                            yield Static(id="hw-cores", classes="col-half")
                        yield Static(
                            f"{b_sec} {theme.tr('Buffers del Modelo LLM (qué está en VRAM vs RAM/CPU con nombre)', 'LLM Model Buffers (VRAM vs RAM/CPU breakdown by name)')}",
                            classes="section-title",
                        )
                        yield DataTable(id="tbl-llm-mem")
                        yield Static(
                            f"{b_sec} {theme.tr('Procesos ocupando VRAM y GTT (con nombre)', 'Processes using VRAM & GTT (by name)')}",
                            classes="section-title",
                        )
                        yield DataTable(id="tbl-vram-procs")
                        with Horizontal(classes="row-2"):
                            with Vertical(classes="col-half"):
                                yield Static(f"{b_dot} {theme.tr('Top Procesos en RAM (con nombre)', 'Top RAM Processes (by name)')}", classes="section-title")
                                yield DataTable(id="tbl-ram-procs")
                            with Vertical(classes="col-half"):
                                yield Static(f"{b_dot} {theme.tr('Top Procesos en CPU (con nombre)', 'Top CPU Processes (by name)')}", classes="section-title")
                                yield DataTable(id="tbl-cpu-procs")

                with TabPane("4 Slots & KV", id="tab-slots"):
                    with VerticalScroll():
                        yield Static(id="slots-kv-summary")
                        yield Static(f"{b_sec} {theme.tr('Detalle completo de /slots', 'Full /slots Details')}", classes="section-title")
                        yield DataTable(id="tbl-slots-full")
                        yield Static(f"{b_sec} {theme.tr('Métricas Prometheus de llama-server', 'llama-server Prometheus Metrics')}", classes="section-title")
                        yield DataTable(id="tbl-prom")

                with TabPane("5 Logs", id="tab-logs"):
                    yield RichLog(id="logs-view", highlight=False, markup=True, wrap=True, max_lines=1000)

                with TabPane("6 Config & Bench", id="tab-config"):
                    with VerticalScroll():
                        yield Static(id="cfg-model")
                        yield Static(id="cfg-options")
                        with Horizontal(id="bench-bar"):
                            yield Button(f"{b_dot} {theme.tr('Correr Micro-Benchmark en vivo (tecla b)', 'Run Live Micro-Benchmark (key b)')}", id="btn-bench", variant="success")
                            yield Static(
                                "  " + theme.tr("Listo para medir TTFT, prefill tok/s y gen tok/s", "Ready to measure TTFT, prefill tok/s & gen tok/s"),
                                id="bench-status",
                            )
                        yield DataTable(id="tbl-bench")

            yield Footer()

        def on_mount(self) -> None:
            theme_name, custom_theme = theme.ACTIVE_THEME.build_textual_theme()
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
            t_ov.add_columns("Slot", theme.tr("Estado", "State"), theme.tr("Contexto", "Context"), theme.tr("Uso %", "Use %"), "Gen", theme.tr("Detalles", "Details"))

            t_turns = self.query_one("#tbl-turns", DataTable)
            t_turns.add_columns(theme.tr("Hora", "Time"), "Prompt tok", "Gen tok", "Prefill tok/s", "Gen tok/s", theme.tr("Duración", "Duration"))

            t_llm = self.query_one("#tbl-llm-mem", DataTable)
            t_llm.add_columns(theme.tr("Componente LLM", "LLM Component"), theme.tr("Ubicación", "Location"), "Backend", theme.tr("Tamaño", "Size"), theme.tr("Detalle", "Details"))

            t_vp = self.query_one("#tbl-vram-procs", DataTable)
            t_vp.add_columns("PID", theme.tr("Proceso", "Process"), "VRAM", theme.tr("GTT (RAM compartida)", "GTT (Shared RAM)"), theme.tr("Comando", "Command"))

            t_rp = self.query_one("#tbl-ram-procs", DataTable)
            t_rp.add_columns("PID", theme.tr("Proceso", "Process"), "RAM (RSS)", "RAM %", "Threads")

            t_cp = self.query_one("#tbl-cpu-procs", DataTable)
            t_cp.add_columns("PID", theme.tr("Proceso", "Process"), "CPU %", "RAM (RSS)", "Threads")

            t_sf = self.query_one("#tbl-slots-full", DataTable)
            t_sf.add_columns("Slot", theme.tr("Estado", "State"), "Task", "n_past / n_ctx", theme.tr("Uso %", "Use %"), theme.tr("Generados", "Generated"), theme.tr("Restan", "Remain"), "Speculative")

            t_pr = self.query_one("#tbl-prom", DataTable)
            t_pr.add_columns(theme.tr("Métrica Prometheus", "Prometheus Metric"), theme.tr("Valor", "Value"))

            t_bn = self.query_one("#tbl-bench", DataTable)
            t_bn.add_columns(theme.tr("Prueba", "Test"), "Prompt", "Gen", "TTFT", "Prefill tok/s", "Gen tok/s", "Total")

        def action_switch_tab(self, tab_id: str) -> None:
            self.query_one("#tabs", TabbedContent).active = tab_id

        def action_toggle_pause(self) -> None:
            self.paused = not self.paused
            if self.last_snap:
                self.query_one("#banner", Static).update(panels.build_status_banner(collector, self.last_snap, self.paused))

        def action_reset_stats(self) -> None:
            collector.reset_history()
            self.notify(theme.tr("Historial y picos reiniciados", "History and peaks reset"))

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
                    f"  {theme.ACTIVE_THEME.bullet} " + theme.tr("Corriendo benchmark (prompt corto + largo)...", "Running benchmark (short + long prompt)...")
                )
            )
            results = benchmark.run_live_benchmark(collector.base_url)
            self.bench_running = False
            self.call_from_thread(self._apply_bench_results, results)

        @work(thread=True, exclusive=True, group="logs")
        def stream_docker_logs(self) -> None:
            log_widget = self.query_one("#logs-view", RichLog)
            cmd = ["docker", "logs", "-f", "--tail=120", constants.CONTAINER_NAME]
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
            self.query_one("#bench-status", Static).update(f"  {theme.ACTIVE_THEME.bullet} {theme.tr('Benchmark completado.', 'Benchmark completed.')}")

        def _apply_snapshot(self, snap: dict[str, Any]) -> None:
            self.last_snap = snap
            self.query_one("#banner", Static).update(panels.build_status_banner(collector, snap, self.paused))

            model_p = panels.build_model_panel(snap)
            hw_p = panels.build_hw_summary_panel(snap)
            self.query_one("#ov-model", Static).update(model_p)
            self.query_one("#ov-hw", Static).update(hw_p)
            self.query_one("#hw-detail", Static).update(hw_p)
            self.query_one("#hw-cores", Static).update(panels.build_cpu_cores_panel(snap))
            self.query_one("#perf-kpis", Static).update(panels.build_perf_kpi_panel(collector, snap))
            self.query_one("#cfg-model", Static).update(model_p)
            self.query_one("#cfg-options", Static).update(panels.build_config_panel(snap))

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
            plt.title(f"{theme.ACTIVE_THEME.section_bullet} {theme.tr('Velocidad en Vivo (Gen tok/s)', 'Live Speed (Gen tok/s)')}")
            plt.ylabel("tok/s")
            if xs:
                plt.plot(xs, gen, label="Gen tok/s", color=theme.ACTIVE_THEME.plot_color("green"))
            p_ov.refresh()

            # Tab 2: Perf plot (Gen + Prompt + Moving average)
            p_tps = self.query_one("#plot-perf-tps", PlotextPlot)
            plt2 = p_tps.plt
            plt2.clear_data()
            plt2.title(f"{theme.ACTIVE_THEME.section_bullet} {theme.tr('Throughput en el Tiempo (Gen vs Media Móvil)', 'Throughput Over Time (Gen vs Moving Avg)')}")
            plt2.ylabel("tok/s")
            if xs:
                ma = [sum(gen[max(0, i - 5) : i + 1]) / min(i + 1, 6) for i in range(len(gen))]
                plt2.plot(xs, gen, label="Gen tok/s", color=theme.ACTIVE_THEME.plot_color("green"))
                plt2.plot(xs, ma, label=theme.tr("Media móvil", "Moving avg"), color=theme.ACTIVE_THEME.plot_color("cyan"))
                if max(prompt, default=0.0) > 0:
                    # Plot prompt throughput directly alongside generation throughput
                    plt2.plot(xs, prompt, label="Prompt tok/s", color=theme.ACTIVE_THEME.plot_color("yellow"))
            p_tps.refresh()

            # Tab 2: GPU / VRAM / CPU % utilization
            p_u = self.query_one("#plot-perf-util", PlotextPlot)
            plt3 = p_u.plt
            plt3.clear_data()
            plt3.title(f"{theme.ACTIVE_THEME.section_bullet} {theme.tr('Utilización GPU / VRAM / CPU (%)', 'GPU / VRAM / CPU Utilization (%)')}")
            plt3.ylabel("%")
            plt3.ylim(0, 100)
            if xs:
                plt3.plot(xs, list(collector.hist_gpu_busy), label="GPU %", color=theme.ACTIVE_THEME.plot_color("magenta"))
                plt3.plot(xs, list(collector.hist_vram_pct), label="VRAM %", color=theme.ACTIVE_THEME.plot_color("yellow"))
                plt3.plot(xs, list(collector.hist_cpu_pct), label="CPU %", color=theme.ACTIVE_THEME.plot_color("cyan"))
            p_u.refresh()

            # Tab 2: Temp & Power
            p_t = self.query_one("#plot-perf-therm", PlotextPlot)
            plt4 = p_t.plt
            plt4.clear_data()
            plt4.title(f"{theme.ACTIVE_THEME.section_bullet} {theme.tr('Temperatura GPU (°C) & Consumo (W)', 'GPU Temperature (°C) & Power (W)')}")
            if xs:
                plt4.plot(xs, list(collector.hist_temp), label="Temp °C", color=theme.ACTIVE_THEME.plot_color("red"))
                plt4.plot(xs, list(collector.hist_power), label="Power W", color=theme.ACTIVE_THEME.plot_color("yellow"))
            p_t.refresh()

        def _update_tables(self, snap: dict[str, Any]) -> None:
            slots = snap["slots"]
            t_ov = self.query_one("#tbl-ov-slots", DataTable)
            t_sf = self.query_one("#tbl-slots-full", DataTable)
            t_ov.clear()
            t_sf.clear()
            if not slots:
                t_ov.add_row("-", theme.tr("Sin datos", "No data"), theme.tr("Esperando /slots...", "Waiting for /slots..."), "-", "-", "-")
                t_sf.add_row("-", theme.tr("Sin datos", "No data"), "-", "-", "-", "-", "-", "-")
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
                        f"{theme.ACTIVE_THEME.bullet} " + (theme.tr("ACTIVO", "ACTIVE") if n_dec > 0 else "PREFILL")
                        if is_proc
                        else f"{theme.ACTIVE_THEME.sub_bullet} IDLE"
                    )
                    task_s = f"#{s['id_task']}" if s.get("id_task") is not None and int(s.get("id_task")) >= 0 else "-"
                    rem_s = str(n_rem) if n_rem is not None and int(n_rem) >= 0 else "-"
                    spec_s = "on" if s.get("speculative") else "off"
                    det = f"task={task_s} · spec={spec_s}"
                    t_ov.add_row(sid, st_lbl, f"{formatting.fmt_int(n_past)}/{formatting.fmt_int(n_ctx)}", f"{pct:.1f}%", f"{formatting.fmt_int(n_dec)}", det)
                    t_sf.add_row(sid, st_lbl, task_s, f"{formatting.fmt_int(n_past)} / {formatting.fmt_int(n_ctx)}", f"{pct:.1f}%", f"{formatting.fmt_int(n_dec)}", rem_s, spec_s)

            # Turn history table
            t_turns = self.query_one("#tbl-turns", DataTable)
            t_turns.clear()
            for turn in collector.turn_history:
                t_turns.add_row(
                    turn["time"],
                    formatting.fmt_int(turn["p_tok"]),
                    formatting.fmt_int(turn["g_tok"]),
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
                    t_llm.add_row(it["component"], it["location"], it["backend"], formatting.fmt_mib(it["mib"]), it["detail"])
                draft_cap = ""
                if br.get("draft_total_layers") is not None:
                    draft_cap = f" · MTP {br.get('draft_offloaded_layers', '?')}/{br.get('draft_total_layers', '?')}"
                t_llm.add_row(
                    "TOTAL LLM (VRAM / RAM)",
                    theme.tr("Resumen", "Summary"),
                    f"{theme.tr('capas', 'layers')} {br.get('offloaded_layers', '?')}/{br.get('total_layers', '?')}{draft_cap}",
                    f"VRAM {formatting.fmt_mib(br['vram_total_mib'])} | RAM {formatting.fmt_mib(br['ram_total_mib'])}",
                    theme.tr("Calculado desde logs de arranque", "Computed from startup logs"),
                )
            else:
                t_llm.add_row("-", theme.tr("Sin datos de arranque", "No startup data"), "-", "-", theme.tr("Esperando logs de IA-Local", "Waiting for IA-Local logs"))

            # Named VRAM / GTT processes
            t_vp = self.query_one("#tbl-vram-procs", DataTable)
            t_vp.clear()
            if snap["vram_procs"]:
                for p in snap["vram_procs"]:
                    t_vp.add_row(str(p["pid"]), p["name"], formatting.fmt_mib(p["vram_mib"]), formatting.fmt_mib(p["gtt_mib"]), p["cmd"])
            else:
                t_vp.add_row("-", theme.tr("Sin procesos detectados", "No processes detected"), "-", "-", theme.tr("Requiere DRM fdinfo (AMD/Intel) o nvidia-smi", "Requires DRM fdinfo (AMD/Intel) or nvidia-smi"))

            # Top named RAM processes
            t_rp = self.query_one("#tbl-ram-procs", DataTable)
            t_rp.clear()
            for p in snap["top_ram_procs"]:
                t_rp.add_row(str(p["pid"]), p["name"], formatting.fmt_mib(p["rss_mib"]), f"{p['ram_pct']:.1f}%", str(p["threads"]))

            # Top named CPU processes
            t_cp = self.query_one("#tbl-cpu-procs", DataTable)
            t_cp.clear()
            for p in snap["top_cpu_procs"]:
                t_cp.add_row(str(p["pid"]), p["name"], f"{p['cpu_pct']:.1f}%", formatting.fmt_mib(p["rss_mib"]), str(p["threads"]))

            # KV Summary + Prometheus metrics in Tab 4
            m = snap["metrics"]
            kv_pct = m.get("llamacpp:kv_cache_usage_ratio", 0.0) * 100.0
            kv_tok = int(m.get("llamacpp:kv_cache_tokens", 0))
            kv_line = Text()
            kv_line.append(theme.tr("KV Cache Global: ", "Global KV Cache: "), style=f"bold {theme.ACTIVE_THEME.cyan}")
            kv_line.append_text(formatting.make_bar(kv_pct, 36))
            kv_line.append(f"  {kv_pct:.1f}% ({formatting.fmt_int(kv_tok)} {theme.tr('tokens en KV', 'tokens in KV')})", style=formatting.color_for_pct(kv_pct))
            self.query_one("#slots-kv-summary", Static).update(
                Panel(kv_line, title=f"{theme.ACTIVE_THEME.section_bullet} {theme.tr('Estado del KV Cache', 'KV Cache Status')}", box=box.ROUNDED, border_style=theme.ACTIVE_THEME.cyan)
            )

            t_pr = self.query_one("#tbl-prom", DataTable)
            t_pr.clear()
            for k in sorted(m.keys()):
                t_pr.add_row(k, f"{m[k]:.4g}")

    LLMMetricsApp().run()
    return 0
