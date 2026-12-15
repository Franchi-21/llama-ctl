"""Command-line arguments and entry point for the monitor/benchmark."""

from __future__ import annotations

import argparse
import os
from pathlib import Path

from rich.console import Console

from . import benchmark, constants, panels, parsers, theme, tui
from .collector import MetricsCollector


def parse_args() -> argparse.Namespace:
    default_state = constants.SCRIPT_DIR / ".last_state.toml"
    state = parsers.parse_state_file(default_state)
    default_port = int(state.get("LAST_PORT") or os.environ.get("PORT", "8081"))

    p = argparse.ArgumentParser(
        description=theme.tr(
            "Monitor gráfico Textual + plotext y benchmark para llama-server.",
            "Interactive Textual + plotext TUI monitor and benchmark for llama-server.",
        )
    )
    p.add_argument("--url", default=None, help=theme.tr("URL base del servidor (ej: http://127.0.0.1:8081)", "Server base URL (e.g. http://127.0.0.1:8081)"))
    p.add_argument("-p", "--port", type=int, default=default_port, help=theme.tr("Puerto local de llama-server", "Local llama-server port"))
    p.add_argument("-i", "--interval", type=float, default=0.8, help=theme.tr("Intervalo de refresco en segundos (default: 0.8)", "Refresh interval in seconds (default: 0.8)"))
    p.add_argument("--models-dir", default=os.environ.get("MODELS_DIR", str(theme._resolve_llama_dir() / "models")))
    p.add_argument("--state-file", default=str(default_state))
    p.add_argument("--theme", default=None, help=theme.tr("Tema TOML a aplicar (por defecto usa el tema activo de llama-ctl)", "TOML theme to apply (follows active llama-ctl theme by default)"))
    p.add_argument("--lang", default=None, choices=["es", "en"], help=theme.tr("Idioma de la interfaz (por defecto sigue llama-ctl)", "Interface language (follows llama-ctl by default)"))
    p.add_argument("--once", action="store_true", help=theme.tr("Muestra un único snapshot en consola y sale", "Print a single console snapshot and exit"))
    p.add_argument("--bench", action="store_true", help=theme.tr("Corre un micro-benchmark HTTP en vivo y sale", "Run a live HTTP micro-benchmark and exit"))
    return p.parse_args()


def main() -> int:
    args = parse_args()
    if args.lang:
        theme.set_active_lang(theme.detect_lang(args.lang))
    theme.set_active_theme(theme.load_monitor_theme(args.theme))
    base_url = args.url or f"http://127.0.0.1:{args.port}"

    if args.bench:
        return benchmark.print_cli_benchmark(base_url)

    collector = MetricsCollector(
        base_url=base_url,
        models_dir=Path(args.models_dir).expanduser(),
        state_file=Path(args.state_file).expanduser(),
    )

    if args.once:
        console = Console()
        snap = collector.collect(force_heavy=True)
        console.print(panels.build_status_banner(collector, snap))
        console.print(panels.build_model_panel(snap))
        console.print(panels.build_hw_summary_panel(snap))
        console.print(panels.build_config_panel(snap))
        return 0

    return tui.run_textual_app(collector, args.interval)
