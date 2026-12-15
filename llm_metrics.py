#!/usr/bin/env python3
"""Entry point for the interactive TUI monitor (Textual + textual-plotext) and live benchmark.

The implementation is split into the `monitor/` package.
"""

from __future__ import annotations

import sys
import types
from pathlib import Path

_ROOT_DIR = Path(__file__).resolve().parent
if str(_ROOT_DIR) not in sys.path:
    sys.path.insert(0, str(_ROOT_DIR))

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

from monitor import benchmark as _benchmark
from monitor import cli as _cli
from monitor import collector as _collector
from monitor import constants as _constants
from monitor import formatting as _formatting
from monitor import hardware as _hardware
from monitor import memory as _memory
from monitor import panels as _panels
from monitor import parsers as _parsers
from monitor import theme as _theme
from monitor import tui as _tui

_EXPORTS: dict[object, tuple[str, ...]] = {
    _constants: (
        "PROJECT_DIR",
        "SCRIPT_DIR",
        "CONTAINER_NAME",
        "GGUF_FILE_TYPES",
        "GGUF_SIZES",
        "GGUF_INT_FMTS",
    ),
    _theme: (
        "DEFAULT_CLI_COLORS",
        "DEFAULT_FZF_COLORS",
        "DEFAULT_STYLE_GLYPHS",
        "ANSI_RICH_MAP",
        "_is_hex6",
        "_norm_rich_color",
        "MonitorTheme",
        "_resolve_llama_dir",
        "_resolve_theme_toml",
        "load_monitor_theme",
        "detect_lang",
        "ACTIVE_LANG",
        "tr",
        "ACTIVE_THEME",
        "set_active_lang",
        "set_active_theme",
    ),
    _formatting: (
        "fmt_int",
        "fmt_mib",
        "color_for_pct",
        "color_for_tps",
        "make_bar",
        "_parse_size_to_mib",
    ),
    _parsers: (
        "parse_state_file",
        "http_get_json",
        "http_get_text",
        "parse_prometheus_metrics",
        "run_docker_cmd",
        "read_gguf_metadata",
    ),
    _hardware: (
        "psutil",
        "_parse_active_dpm_clock",
        "read_gpu_stats",
        "read_cpu_ram_stats",
        "read_vram_processes",
        "read_top_ram_cpu_processes",
    ),
    _memory: ("parse_llm_memory_breakdown",),
    _benchmark: ("run_live_benchmark", "print_cli_benchmark"),
    _collector: ("MetricsCollector",),
    _panels: (
        "build_status_banner",
        "build_model_panel",
        "build_hw_summary_panel",
        "build_cpu_cores_panel",
        "build_config_panel",
        "build_perf_kpi_panel",
    ),
    _tui: ("run_textual_app",),
    _cli: ("parse_args", "main"),
}

_SYNC_ATTRS: dict[str, tuple[object, str]] = {}
for _module, _names in _EXPORTS.items():
    for _name in _names:
        globals()[_name] = getattr(_module, _name)
        _SYNC_ATTRS[_name] = (_module, _name)


class _CompatModule(types.ModuleType):
    """Propagate monkeypatches on re-exported helpers to their source module."""

    def __setattr__(self, name: str, value: object) -> None:
        target = _SYNC_ATTRS.get(name)
        if target is not None:
            setattr(target[0], target[1], value)
        super().__setattr__(name, value)


sys.modules[__name__].__class__ = _CompatModule

if __name__ == "__main__":
    sys.exit(_cli.main())
