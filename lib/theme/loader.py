#!/usr/bin/env python3
"""Lightweight TOML theme loader for llama-ctl (stdlib only)."""

import os
import sys
import tomllib

DEFAULTS_CLI = {
    "cyan": "7dcfff",
    "blue": "7aa2f7",
    "magenta": "bb9af7",
    "green": "9ece6a",
    "yellow": "e0af68",
    "red": "f7768e",
    "white": "c0caf5",
    "muted": "565f89",
}

DEFAULTS_FZF = {
    "bg_plus": "#24283b",
    "fg": "#c0caf5",
    "fg_plus": "#ffffff",
    "hl": "#7dcfff",
    "hl_plus": "#7dcfff:bold",
    "border": "#565f89",
    "label": "#7aa2f7:bold",
    "header": "#a9b1d6",
    "prompt": "#bb9af7:bold",
    "pointer": "#7dcfff:bold",
    "marker": "#9ece6a:bold",
    "info": "#565f89",
    "separator": "#3b4261",
    "gutter": "#1f2335",
    "preview_border": "#565f89",
    "preview_label": "#9ece6a:bold",
    "footer": "#565f89",
}

DEFAULTS_STYLE = {
    "border": "rounded",
    "pointer": "▶",
    "marker": "✓",
    "scrollbar": "▌",
    "separator": "─",
    "bullet": "•",
    "sub_bullet": "◦",
    "section_bullet": "◆",
}

FZF_KEY_MAP = {
    "bg_plus": "bg+",
    "fg": "fg",
    "fg_plus": "fg+",
    "hl": "hl",
    "hl_plus": "hl+",
    "border": "border",
    "label": "label",
    "header": "header",
    "prompt": "prompt",
    "pointer": "pointer",
    "marker": "marker",
    "info": "info",
    "separator": "separator",
    "gutter": "gutter",
    "preview_border": "preview-border",
    "preview_label": "preview-label",
    "footer": "footer",
}


def load_theme(path: str) -> dict:
    ext = os.path.splitext(path)[1].lower()
    if ext != ".toml":
        raise ValueError("Only .toml theme files are supported")
    with open(path, "rb") as f:
        data = tomllib.load(f)
    if not isinstance(data, dict):
        raise ValueError("Theme root must be a TOML table")
    return data


def clean_hex(val: str) -> str:
    return str(val).strip().lstrip("#")


ANSI_BG_MAP = {
    "black": 40,
    "red": 41,
    "green": 42,
    "yellow": 43,
    "blue": 44,
    "magenta": 45,
    "cyan": 46,
    "white": 47,
    "brblack": 100,
}


def hex_to_ansi_bg(color_str: str) -> str:
    h = clean_hex(color_str).split(":")[0].lower()
    if h in ANSI_BG_MAP:
        return f"\033[{ANSI_BG_MAP[h]}m   \033[0m"
    if len(h) == 6:
        try:
            r, g, b = int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)
            return f"\033[48;2;{r};{g};{b}m   \033[0m"
        except ValueError:
            pass
    return "   "


def cmd_env(path: str) -> None:
    data = load_theme(path)
    name = str(data.get("name") or os.path.splitext(os.path.basename(path))[0])
    desc = str(data.get("description") or "").replace("\n", " ")

    cli = dict(DEFAULTS_CLI)
    if isinstance(data.get("cli"), dict):
        for k, v in data["cli"].items():
            if k in cli and v:
                cli[k] = clean_hex(v)

    fzf = dict(DEFAULTS_FZF)
    if isinstance(data.get("fzf"), dict):
        for k, v in data["fzf"].items():
            if k in fzf and v:
                fzf[k] = str(v).strip()

    style = dict(DEFAULTS_STYLE)
    if isinstance(data.get("style"), dict):
        for k, v in data["style"].items():
            if k in style and v:
                style[k] = str(v)

    fzf_color_str = ",".join(f"{FZF_KEY_MAP[k]}:{fzf[k]}" for k in FZF_KEY_MAP)

    print(f"THEME_NAME={name}")
    print(f"THEME_DESC={desc}")
    for k, v in cli.items():
        print(f"CLI_{k.upper()}={v}")
    print(f"FZF_COLOR={fzf_color_str}")
    for k, v in style.items():
        print(f"STYLE_{k.upper()}={v}")


def cmd_preview(path: str) -> None:
    data = load_theme(path)
    name = str(data.get("name") or os.path.splitext(os.path.basename(path))[0])
    desc = str(data.get("description") or "")
    fmt = os.path.splitext(path)[1].lstrip(".").upper()

    cli = dict(DEFAULTS_CLI)
    if isinstance(data.get("cli"), dict):
        for k, v in data["cli"].items():
            if k in cli and v:
                cli[k] = clean_hex(v)

    style = dict(DEFAULTS_STYLE)
    if isinstance(data.get("style"), dict):
        for k, v in data["style"].items():
            if k in style and v:
                style[k] = str(v)

    swatches = " ".join(
        f"{hex_to_ansi_bg(cli[k])} {k}:{('#' + cli[k]) if len(cli[k]) == 6 and all(c in '0123456789abcdefABCDEF' for c in cli[k]) else cli[k]}"
        for k in ("cyan", "blue", "magenta", "green", "yellow", "red")
    )
    lines = [
        f"{style['section_bullet']} {name} [{fmt}]",
        f"{style['bullet']} {path}",
    ]
    if desc:
        lines.append(f"{style['sub_bullet']} {desc}")
    lines.append("")
    lines.append(f"Palette: {swatches}")
    lines.append(
        f"Style:   border={style['border']} · pointer={style['pointer']} · marker={style['marker']} · scrollbar={style['scrollbar']} · bullets={style['section_bullet']} {style['bullet']} {style['sub_bullet']}"
    )
    print("\\n".join(lines).replace("|", "/"))


def main() -> int:
    if len(sys.argv) < 3:
        return 1
    mode, path = sys.argv[1], sys.argv[2]
    try:
        if mode == "--env":
            cmd_env(path)
        elif mode == "--preview":
            cmd_preview(path)
        else:
            return 1
    except Exception as exc:
        print(f"ERROR={exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
