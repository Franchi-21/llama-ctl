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
        from textual.coordinate import Coordinate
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
            Binding("s", "sort_cursor_column", theme.tr("Ordenar columna", "Sort column"), show=True),
            Binding("q", "quit", theme.tr("Salir", "Quit"), show=True),
        ]

        def __init__(self) -> None:
            super().__init__()
            self.paused = False
            self.bench_running = False
            self._log_stop = threading.Event()
            self._log_proc: subprocess.Popen[str] | None = None
            self.last_snap: dict[str, Any] | None = None
            self._table_cache: dict[str, tuple[tuple[str, ...], tuple[tuple[str, ...], ...]]] = {}
            self._table_sources: dict[str, tuple[tuple[str, ...], tuple[tuple[str, ...], ...], tuple[tuple[Any, ...], ...] | None]] = {}
            self._sort_state: dict[str, tuple[int, bool]] = {}
            self._column_titles: dict[str, list[str]] = {}
            self._static_cache: dict[str, object] = {}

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

        def _init_table_columns(self, selector: str, columns: list[str]) -> None:
            tbl = self.query_one(selector, DataTable)
            tbl.add_columns(*columns)
            self._column_titles[selector] = list(columns)

        def _init_tables(self) -> None:
            self._init_table_columns(
                "#tbl-ov-slots",
                ["Slot", theme.tr("Estado", "State"), theme.tr("Contexto", "Context"), theme.tr("Uso %", "Use %"), "Gen", theme.tr("Detalles", "Details")],
            )
            self._init_table_columns(
                "#tbl-turns",
                [theme.tr("Hora", "Time"), "Prompt tok", "Gen tok", "Prefill tok/s", "Gen tok/s", theme.tr("Duración", "Duration")],
            )
            self._init_table_columns(
                "#tbl-llm-mem",
                [theme.tr("Componente LLM", "LLM Component"), theme.tr("Ubicación", "Location"), "Backend", theme.tr("Tamaño", "Size"), theme.tr("Detalle", "Details")],
            )
            self._init_table_columns(
                "#tbl-vram-procs",
                ["PID", theme.tr("Proceso", "Process"), "VRAM", theme.tr("GTT (RAM compartida)", "GTT (Shared RAM)"), theme.tr("Comando", "Command")],
            )
            self._init_table_columns("#tbl-ram-procs", ["PID", theme.tr("Proceso", "Process"), "RAM (RSS)", "RAM %", "Threads"])
            self._init_table_columns("#tbl-cpu-procs", ["PID", theme.tr("Proceso", "Process"), "CPU %", "RAM (RSS)", "Threads"])
            self._init_table_columns(
                "#tbl-slots-full",
                ["Slot", theme.tr("Estado", "State"), "Task", "n_past / n_ctx", theme.tr("Uso %", "Use %"), theme.tr("Generados", "Generated"), theme.tr("Restan", "Remain"), "Speculative"],
            )
            self._init_table_columns("#tbl-prom", [theme.tr("Métrica Prometheus", "Prometheus Metric"), theme.tr("Valor", "Value")])
            self._init_table_columns(
                "#tbl-bench",
                [theme.tr("Prueba", "Test"), "Prompt", "Gen", "TTFT", "Prefill tok/s", "Gen tok/s", "Total"],
            )

        @staticmethod
        def _unique_row_keys(keys: list[str]) -> list[str]:
            seen: dict[str, int] = {}
            out: list[str] = []
            for key in keys:
                count = seen.get(key, 0)
                seen[key] = count + 1
                out.append(key if count == 0 else f"{key}#{count}")
            return out

        def _sync_table(
            self,
            selector: str,
            rows: list[tuple[str, ...]],
            keys: list[str],
            sort_values: list[tuple[Any, ...]] | None = None,
        ) -> None:
            unique_keys = tuple(self._unique_row_keys(keys))
            if len(unique_keys) != len(rows):
                unique_keys = tuple(f"row-{i}" for i in range(len(rows)))
            row_values = tuple(rows)
            sort_tuples = tuple(sort_values) if sort_values is not None else None
            source = (unique_keys, row_values, sort_tuples)
            if self._table_sources.get(selector) == source:
                return
            self._table_sources[selector] = source
            self._render_table_source(selector)

        def _render_table_source(self, selector: str) -> None:
            source = self._table_sources.get(selector)
            if source is None:
                return
            unique_keys, row_values, sort_tuples = source
            order = list(range(len(row_values)))
            sort_state = self._sort_state.get(selector)
            if sort_state is not None:
                col_idx, reverse = sort_state
                values = sort_tuples if sort_tuples is not None else row_values
                if col_idx >= 0:
                    def _sort_key(idx: int) -> tuple[bool, Any]:
                        vals = values[idx]
                        if col_idx >= len(vals):
                            return (True, 0)
                        val = vals[col_idx]
                        return (val is None, val if val is not None else 0)

                    try:
                        order.sort(key=_sort_key, reverse=reverse)
                    except TypeError:
                        order.sort(
                            key=lambda idx: row_values[idx][col_idx] if col_idx < len(row_values[idx]) else "",
                            reverse=reverse,
                        )
                # Keep the LLM summary row pinned at the bottom while sorting.
                if selector == "#tbl-llm-mem" and "llm-total" in unique_keys:
                    order = [idx for idx in order if unique_keys[idx] != "llm-total"] + [
                        idx for idx in order if unique_keys[idx] == "llm-total"
                    ]
            ordered_keys = tuple(unique_keys[idx] for idx in order)
            ordered_rows = tuple(row_values[idx] for idx in order)
            self._apply_table_rows(selector, ordered_keys, ordered_rows)

        def _apply_table_rows(
            self,
            selector: str,
            unique_keys: tuple[str, ...],
            row_values: tuple[tuple[str, ...], ...],
        ) -> None:
            tbl = self.query_one(selector, DataTable)
            new_state = (unique_keys, row_values)
            old_state = self._table_cache.get(selector)
            if old_state == new_state:
                return

            old_keys, old_rows = old_state if old_state is not None else ((), ())
            cursor = tbl.cursor_coordinate
            old_scroll_x = float(tbl.scroll_x)
            old_scroll_y = float(tbl.scroll_y)

            if old_state is not None and old_keys == unique_keys:
                for row_idx, (old_row, new_row) in enumerate(zip(old_rows, row_values)):
                    for col_idx, (old_val, new_val) in enumerate(zip(old_row, new_row)):
                        if old_val != new_val:
                            tbl.update_cell_at(Coordinate(row_idx, col_idx), new_val, update_width=True)
                self._table_cache[selector] = new_state
                return

            tbl.clear()
            for key, row in zip(unique_keys, row_values):
                tbl.add_row(*row, key=key)
            self._table_cache[selector] = new_state

            row_count = len(row_values)
            col_count = len(tbl.columns)
            if row_count > 0:
                try:
                    tbl.move_cursor(
                        row=min(max(cursor.row, 0), row_count - 1),
                        column=min(max(cursor.column, 0), max(col_count - 1, 0)),
                        animate=False,
                        scroll=False,
                    )
                except Exception:
                    pass

            def _restore_table_scroll() -> None:
                try:
                    target_x = min(max(old_scroll_x, 0.0), tbl.max_scroll_x)
                    target_y = min(max(old_scroll_y, 0.0), tbl.max_scroll_y)
                    if abs(tbl.scroll_x - target_x) > 0.01 or abs(tbl.scroll_y - target_y) > 0.01:
                        tbl.scroll_to(x=target_x, y=target_y, animate=False, immediate=True)
                except Exception:
                    pass

            tbl.call_after_refresh(_restore_table_scroll)

        def _update_sort_headers(self, selector: str) -> None:
            try:
                tbl = self.query_one(selector, DataTable)
            except Exception:
                return
            titles = self._column_titles.get(selector, [])
            state = self._sort_state.get(selector)
            active_col = state[0] if state is not None else -1
            indicator = (" ▼" if state[1] else " ▲") if state is not None else ""
            for idx, column in enumerate(tbl.ordered_columns):
                base = titles[idx] if idx < len(titles) else column.label.plain.rstrip(" ▲▼")
                column.label = Text(base + (indicator if idx == active_col else ""))
            try:
                tbl._require_update_dimensions = True
            except Exception:
                pass
            tbl.refresh(layout=True)

        def _cycle_sort(self, selector: str, col_idx: int) -> None:
            current = self._sort_state.get(selector)
            if current is None or current[0] != col_idx:
                self._sort_state[selector] = (col_idx, False)
            elif not current[1]:
                self._sort_state[selector] = (col_idx, True)
            else:
                self._sort_state.pop(selector, None)
            self._update_sort_headers(selector)
            self._render_table_source(selector)

        def on_data_table_header_selected(self, event: DataTable.HeaderSelected) -> None:
            tbl = event.data_table
            if tbl.id:
                self._cycle_sort(f"#{tbl.id}", event.column_index)

        def _set_static_if_changed(self, selector: str, signature: object, build: Any) -> None:
            if self._static_cache.get(selector) == signature:
                return
            self._static_cache[selector] = signature
            self.query_one(selector, Static).update(build())

        def _capture_pane_scroll(self) -> tuple[str, float] | None:
            try:
                tabs = self.query_one("#tabs", TabbedContent)
                pane_id = tabs.active
                if not pane_id:
                    return None
                pane = self.query_one(f"#{pane_id}", TabPane)
                scroller = pane.query_one(VerticalScroll)
                return (pane_id, float(scroller.scroll_y))
            except Exception:
                return None

        def _restore_pane_scroll(self, saved: tuple[str, float] | None) -> None:
            if saved is None:
                return
            pane_id, old_y = saved

            def _restore() -> None:
                try:
                    if self.query_one("#tabs", TabbedContent).active != pane_id:
                        return
                    pane = self.query_one(f"#{pane_id}", TabPane)
                    scroller = pane.query_one(VerticalScroll)
                    target = min(max(old_y, 0.0), scroller.max_scroll_y)
                    if abs(scroller.scroll_y - target) > 0.01:
                        scroller.scroll_to(y=target, animate=False, immediate=True)
                except Exception:
                    pass

            self.call_after_refresh(_restore)

        @staticmethod
        def _model_panel_sig(snap: dict[str, Any]) -> tuple[Any, ...]:
            gguf = snap["gguf"]
            state = snap["state"]
            props = snap["props"]
            br = snap["llm_breakdown"]
            dgs = props.get("default_generation_settings") or {}
            return (
                tuple(sorted((k, str(v)) for k, v in gguf.items())),
                state.get("LAST_MODEL_FILE"),
                state.get("LAST_ROUTER_MODE"),
                state.get("LAST_CTX_SIZE"),
                state.get("LAST_MMPROJ_FILE"),
                state.get("LAST_MTP_FILE"),
                state.get("LAST_SPEC_TYPE"),
                bool(props.get("model_path")),
                dgs.get("n_ctx"),
                br.get("available"),
                br.get("offloaded_layers"),
                br.get("total_layers"),
                br.get("vram_total_mib"),
                br.get("ram_total_mib"),
            )

        @staticmethod
        def _hw_summary_sig(snap: dict[str, Any]) -> tuple[Any, ...]:
            m = snap["metrics"]
            gpu = snap["gpu"]
            sys_info = snap["sys"]
            return (
                m.get("llamacpp:kv_cache_usage_ratio", 0.0),
                m.get("llamacpp:kv_cache_tokens", 0),
                gpu.get("available"),
                gpu.get("vendor"),
                gpu.get("vram_used_mib"),
                gpu.get("vram_total_mib"),
                gpu.get("vram_used_gb"),
                gpu.get("vram_total_gb"),
                gpu.get("gtt_used_mib"),
                gpu.get("gtt_total_mib"),
                gpu.get("gtt_used_gb"),
                gpu.get("gtt_total_gb"),
                gpu.get("busy_pct"),
                gpu.get("temp_c"),
                gpu.get("temp_junction_c"),
                gpu.get("power_w"),
                gpu.get("power_cap_w"),
                gpu.get("fan_rpm"),
                gpu.get("sclk"),
                gpu.get("mclk"),
                sys_info.get("cpu_pct"),
                sys_info.get("cpu_freq_mhz"),
                sys_info.get("cores_phys"),
                sys_info.get("cores_log"),
                sys_info.get("ram_used_gb"),
                sys_info.get("ram_total_gb"),
                sys_info.get("ram_pct"),
                sys_info.get("swap_used_gb"),
                sys_info.get("swap_total_gb"),
                sys_info.get("swap_pct"),
                sys_info.get("disk_r_mbs"),
                sys_info.get("disk_w_mbs"),
            )

        @staticmethod
        def _perf_kpi_sig(collector: MetricsCollector, snap: dict[str, Any]) -> tuple[Any, ...]:
            m = snap["metrics"]
            gpu = snap["gpu"]
            return (
                m.get("llamacpp:tokens_predicted_total", 0.0),
                m.get("llamacpp:tokens_predicted_seconds_total", 0.0),
                m.get("llamacpp:prompt_tokens_total", 0.0),
                m.get("llamacpp:prompt_seconds_total", 0.0),
                m.get("llamacpp:predicted_tokens_seconds", 0.0),
                m.get("llamacpp:prompt_tokens_seconds", 0.0),
                gpu.get("power_w"),
                collector.live_gen_tps,
                collector.live_prompt_tps,
                collector.peak_gen_tps,
            )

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

        def action_sort_cursor_column(self) -> None:
            focused = self.focused
            if isinstance(focused, DataTable) and focused.id:
                self._cycle_sort(f"#{focused.id}", focused.cursor_column)
            else:
                self.notify(
                    theme.tr(
                        "Enfocá una tabla (click o Tab), movete a la columna y presioná s para ordenar.",
                        "Focus a table (click or Tab), move to the column, and press s to sort.",
                    )
                )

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
            rows: list[tuple[str, ...]] = []
            keys: list[str] = []
            sort_values: list[tuple[Any, ...]] = []
            for idx, r in enumerate(results):
                keys.append(f"bench-{idx}")
                if r["ok"]:
                    rows.append(
                        (
                            r["name"],
                            f"{r['prompt_tok']} tok",
                            f"{r['gen_tok']} tok",
                            f"{r['ttft_ms']:.0f} ms",
                            f"{r['prompt_tps']:.1f}",
                            f"{r['gen_tps']:.1f}",
                            f"{r['elapsed_s']:.2f} s",
                        )
                    )
                    sort_values.append(
                        (
                            str(r["name"]).lower(),
                            int(r["prompt_tok"]),
                            int(r["gen_tok"]),
                            float(r["ttft_ms"]),
                            float(r["prompt_tps"]),
                            float(r["gen_tps"]),
                            float(r["elapsed_s"]),
                        )
                    )
                else:
                    rows.append((r["name"], "-", "-", "-", "-", f"ERR: {r['error'][:30]}", f"{r['elapsed_s']:.1f} s"))
                    sort_values.append((str(r["name"]).lower(), 0, 0, 0.0, 0.0, 0.0, float(r["elapsed_s"])))
            self._sync_table("#tbl-bench", rows, keys, sort_values)
            self.query_one("#bench-status", Static).update(f"  {theme.ACTIVE_THEME.bullet} {theme.tr('Benchmark completado.', 'Benchmark completed.')}")

        def _apply_snapshot(self, snap: dict[str, Any]) -> None:
            self.last_snap = snap
            pane_scroll = self._capture_pane_scroll()
            self.query_one("#banner", Static).update(panels.build_status_banner(collector, snap, self.paused))

            model_sig = self._model_panel_sig(snap)
            model_builder = lambda: panels.build_model_panel(snap)
            self._set_static_if_changed("#ov-model", model_sig, model_builder)
            self._set_static_if_changed("#cfg-model", model_sig, model_builder)

            hw_sig = self._hw_summary_sig(snap)
            hw_builder = lambda: panels.build_hw_summary_panel(snap)
            self._set_static_if_changed("#ov-hw", hw_sig, hw_builder)
            self._set_static_if_changed("#hw-detail", hw_sig, hw_builder)
            self._set_static_if_changed(
                "#hw-cores",
                tuple(snap["sys"].get("per_cpu") or []),
                lambda: panels.build_cpu_cores_panel(snap),
            )
            self._set_static_if_changed(
                "#perf-kpis",
                self._perf_kpi_sig(collector, snap),
                lambda: panels.build_perf_kpi_panel(collector, snap),
            )
            self._set_static_if_changed(
                "#cfg-options",
                tuple(sorted(snap["state"].items())),
                lambda: panels.build_config_panel(snap),
            )

            self._update_plots()
            self._update_tables(snap)
            self._restore_pane_scroll(pane_scroll)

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
            ov_rows: list[tuple[str, ...]] = []
            ov_keys: list[str] = []
            ov_sorts: list[tuple[Any, ...]] = []
            sf_rows: list[tuple[str, ...]] = []
            sf_keys: list[str] = []
            sf_sorts: list[tuple[Any, ...]] = []
            if not slots:
                ov_rows.append(("-", theme.tr("Sin datos", "No data"), theme.tr("Esperando /slots...", "Waiting for /slots..."), "-", "-", "-"))
                ov_keys.append("empty")
                ov_sorts.append((-1, "", -1, -1.0, -1, ""))
                sf_rows.append(("-", theme.tr("Sin datos", "No data"), "-", "-", "-", "-", "-", "-"))
                sf_keys.append("empty")
                sf_sorts.append((-1, "", -1, -1, -1.0, -1, -1, ""))
            else:
                for s in slots[:12]:
                    if not isinstance(s, dict):
                        continue
                    sid = str(s.get("id", 0))
                    try:
                        slot_num = int(s.get("id") or 0)
                    except (TypeError, ValueError):
                        slot_num = -1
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
                    raw_task = s.get("id_task")
                    try:
                        task_num = int(raw_task) if raw_task is not None else -1
                    except (TypeError, ValueError):
                        task_num = -1
                    task_s = f"#{task_num}" if task_num >= 0 else "-"
                    try:
                        rem_num = int(n_rem) if n_rem is not None and int(n_rem) >= 0 else -1
                    except (TypeError, ValueError):
                        rem_num = -1
                    rem_s = str(rem_num) if rem_num >= 0 else "-"
                    spec_s = "on" if s.get("speculative") else "off"
                    det = f"task={task_s} · spec={spec_s}"
                    ov_rows.append((sid, st_lbl, f"{formatting.fmt_int(n_past)}/{formatting.fmt_int(n_ctx)}", f"{pct:.1f}%", f"{formatting.fmt_int(n_dec)}", det))
                    ov_keys.append(f"slot-{sid}")
                    ov_sorts.append((slot_num, st_lbl, n_past, pct, n_dec, det))
                    sf_rows.append((sid, st_lbl, task_s, f"{formatting.fmt_int(n_past)} / {formatting.fmt_int(n_ctx)}", f"{pct:.1f}%", f"{formatting.fmt_int(n_dec)}", rem_s, spec_s))
                    sf_keys.append(f"slot-{sid}")
                    sf_sorts.append((slot_num, st_lbl, task_num, n_past, pct, n_dec, rem_num, spec_s))
            self._sync_table("#tbl-ov-slots", ov_rows, ov_keys, ov_sorts)
            self._sync_table("#tbl-slots-full", sf_rows, sf_keys, sf_sorts)

            # Turn history table
            turn_rows: list[tuple[str, ...]] = []
            turn_sorts: list[tuple[Any, ...]] = []
            for turn in collector.turn_history:
                turn_rows.append(
                    (
                        turn["time"],
                        formatting.fmt_int(turn["p_tok"]),
                        formatting.fmt_int(turn["g_tok"]),
                        f"{turn['p_tps']:.1f}",
                        f"{turn['g_tps']:.1f}",
                        f"{turn['dur']:.1f}s",
                    )
                )
                turn_sorts.append((turn["time"], turn["p_tok"], turn["g_tok"], turn["p_tps"], turn["g_tps"], turn["dur"]))
            self._sync_table(
                "#tbl-turns",
                turn_rows,
                [f"turn-{i}" for i in range(len(turn_rows))],
                turn_sorts,
            )

            # LLM buffer breakdown across VRAM vs RAM/CPU
            br = snap["llm_breakdown"]
            llm_rows: list[tuple[str, ...]] = []
            llm_keys: list[str] = []
            llm_sorts: list[tuple[Any, ...]] = []
            if br.get("items"):
                for it in br["items"]:
                    llm_rows.append((it["component"], it["location"], it["backend"], formatting.fmt_mib(it["mib"]), it["detail"]))
                    llm_keys.append(f"llm-{it['component']}|{it['backend']}|{it['location']}")
                    llm_sorts.append(
                        (
                            str(it["component"]).lower(),
                            str(it["location"]).lower(),
                            str(it["backend"]).lower(),
                            float(it["mib"]),
                            str(it["detail"]).lower(),
                        )
                    )
                draft_cap = ""
                if br.get("draft_total_layers") is not None:
                    draft_cap = f" · MTP {br.get('draft_offloaded_layers', '?')}/{br.get('draft_total_layers', '?')}"
                total_loc = theme.tr("Resumen", "Summary")
                total_detail = theme.tr("Calculado desde logs de arranque", "Computed from startup logs")
                llm_rows.append(
                    (
                        "TOTAL LLM (VRAM / RAM)",
                        total_loc,
                        f"{theme.tr('capas', 'layers')} {br.get('offloaded_layers', '?')}/{br.get('total_layers', '?')}{draft_cap}",
                        f"VRAM {formatting.fmt_mib(br['vram_total_mib'])} | RAM {formatting.fmt_mib(br['ram_total_mib'])}",
                        total_detail,
                    )
                )
                llm_keys.append("llm-total")
                total_mib = float(br.get("vram_total_mib") or 0.0) + float(br.get("ram_total_mib") or 0.0)
                llm_sorts.append(("total llm (vram / ram)", total_loc.lower(), "", total_mib, total_detail.lower()))
            else:
                no_data = theme.tr("Sin datos de arranque", "No startup data")
                waiting = theme.tr("Esperando logs de IA-Local", "Waiting for IA-Local logs")
                llm_rows.append(("-", no_data, "-", "-", waiting))
                llm_keys.append("llm-empty")
                llm_sorts.append(("-", no_data.lower(), "", -1.0, waiting.lower()))
            self._sync_table("#tbl-llm-mem", llm_rows, llm_keys, llm_sorts)

            # Named VRAM / GTT processes
            vram_rows: list[tuple[str, ...]] = []
            vram_keys: list[str] = []
            vram_sorts: list[tuple[Any, ...]] = []
            if snap["vram_procs"]:
                for p in snap["vram_procs"]:
                    vram_rows.append((str(p["pid"]), p["name"], formatting.fmt_mib(p["vram_mib"]), formatting.fmt_mib(p["gtt_mib"]), p["cmd"]))
                    vram_keys.append(f"vram-{p['pid']}")
                    vram_sorts.append((int(p["pid"]), str(p["name"]).lower(), float(p["vram_mib"]), float(p["gtt_mib"]), str(p["cmd"]).lower()))
            else:
                no_procs = theme.tr("Sin procesos detectados", "No processes detected")
                req = theme.tr("Requiere DRM fdinfo (AMD/Intel) o nvidia-smi", "Requires DRM fdinfo (AMD/Intel) or nvidia-smi")
                vram_rows.append(("-", no_procs, "-", "-", req))
                vram_keys.append("vram-empty")
                vram_sorts.append((-1, no_procs.lower(), -1.0, -1.0, req.lower()))
            self._sync_table("#tbl-vram-procs", vram_rows, vram_keys, vram_sorts)

            # Top named RAM processes
            ram_rows: list[tuple[str, ...]] = []
            ram_keys: list[str] = []
            ram_sorts: list[tuple[Any, ...]] = []
            for p in snap["top_ram_procs"]:
                ram_rows.append((str(p["pid"]), p["name"], formatting.fmt_mib(p["rss_mib"]), f"{p['ram_pct']:.1f}%", str(p["threads"])))
                ram_keys.append(f"ram-{p['pid']}")
                ram_sorts.append((int(p["pid"]), str(p["name"]).lower(), float(p["rss_mib"]), float(p["ram_pct"]), int(p["threads"])))
            self._sync_table("#tbl-ram-procs", ram_rows, ram_keys, ram_sorts)

            # Top named CPU processes
            cpu_rows: list[tuple[str, ...]] = []
            cpu_keys: list[str] = []
            cpu_sorts: list[tuple[Any, ...]] = []
            for p in snap["top_cpu_procs"]:
                cpu_rows.append((str(p["pid"]), p["name"], f"{p['cpu_pct']:.1f}%", formatting.fmt_mib(p["rss_mib"]), str(p["threads"])))
                cpu_keys.append(f"cpu-{p['pid']}")
                cpu_sorts.append((int(p["pid"]), str(p["name"]).lower(), float(p["cpu_pct"]), float(p["rss_mib"]), int(p["threads"])))
            self._sync_table("#tbl-cpu-procs", cpu_rows, cpu_keys, cpu_sorts)

            # KV Summary + Prometheus metrics in Tab 4
            m = snap["metrics"]
            kv_pct = m.get("llamacpp:kv_cache_usage_ratio", 0.0) * 100.0
            kv_tok = int(m.get("llamacpp:kv_cache_tokens", 0))

            def _build_kv_summary() -> Panel:
                kv_line = Text()
                kv_line.append(theme.tr("KV Cache Global: ", "Global KV Cache: "), style=f"bold {theme.ACTIVE_THEME.cyan}")
                kv_line.append_text(formatting.make_bar(kv_pct, 36))
                kv_line.append(f"  {kv_pct:.1f}% ({formatting.fmt_int(kv_tok)} {theme.tr('tokens en KV', 'tokens in KV')})", style=formatting.color_for_pct(kv_pct))
                return Panel(
                    kv_line,
                    title=f"{theme.ACTIVE_THEME.section_bullet} {theme.tr('Estado del KV Cache', 'KV Cache Status')}",
                    box=box.ROUNDED,
                    border_style=theme.ACTIVE_THEME.cyan,
                )

            self._set_static_if_changed("#slots-kv-summary", (kv_pct, kv_tok), _build_kv_summary)

            metric_keys = sorted(m.keys())
            prom_rows = [(k, f"{m[k]:.4g}") for k in metric_keys]
            prom_keys = [f"prom-{k}" for k in metric_keys]
            prom_sorts = [(k, float(m[k])) for k in metric_keys]
            self._sync_table("#tbl-prom", prom_rows, prom_keys, prom_sorts)

    LLMMetricsApp().run()
    return 0
