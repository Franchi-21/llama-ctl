"""Formatting, colors, progress bars, and size-unit helpers."""

from __future__ import annotations

from rich.text import Text

from . import theme as ui_theme


def fmt_int(n: float | int) -> str:
    return f"{int(n):,}".replace(",", ".")


def fmt_mib(mib: float) -> str:
    if mib >= 1024.0:
        return f"{mib / 1024.0:.2f} GB"
    return f"{mib:.1f} MiB"


def color_for_pct(pct: float) -> str:
    if pct >= 90:
        return f"bold {ui_theme.ACTIVE_THEME.red}"
    if pct >= 75:
        return f"bold {ui_theme.ACTIVE_THEME.yellow}"
    if pct >= 50:
        return f"bold {ui_theme.ACTIVE_THEME.cyan}"
    return f"bold {ui_theme.ACTIVE_THEME.green}"


def color_for_tps(tps: float) -> str:
    if tps <= 0.01:
        return f"dim {ui_theme.ACTIVE_THEME.white}"
    if tps >= 40:
        return f"bold {ui_theme.ACTIVE_THEME.green}"
    if tps >= 18:
        return f"bold {ui_theme.ACTIVE_THEME.cyan}"
    if tps >= 8:
        return f"bold {ui_theme.ACTIVE_THEME.yellow}"
    return f"bold {ui_theme.ACTIVE_THEME.magenta}"


def make_bar(pct: float, width: int = 20) -> Text:
    pct = max(0.0, min(100.0, pct))
    filled = int(round((pct / 100.0) * width))
    empty = max(0, width - filled)
    t = Text()
    t.append("█" * filled, style=color_for_pct(pct))
    t.append("░" * empty, style=ui_theme.ACTIVE_THEME.muted)
    return t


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
