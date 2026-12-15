"""Theme loading, language selection, and active UI state for the monitor."""

from __future__ import annotations

import os
import re
import tomllib
from pathlib import Path
from typing import Any

from .constants import PROJECT_DIR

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
    env_file = PROJECT_DIR / ".env"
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
    for d in (llama_dir / "themes", PROJECT_DIR / "themes"):
        cand1 = d / f"{cleaned}.toml"
        if cand1.is_file():
            return cand1
        cand2 = d / cleaned
        if cand2.is_file() and cand2.suffix.lower() == ".toml":
            return cand2
    fallback = PROJECT_DIR / "themes" / "tokyo-night.toml"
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



def set_active_lang(lang: str) -> None:
    global ACTIVE_LANG
    ACTIVE_LANG = lang


def set_active_theme(new_theme: MonitorTheme) -> None:
    global ACTIVE_THEME
    ACTIVE_THEME = new_theme
