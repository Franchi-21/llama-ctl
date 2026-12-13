# Visual Themes (`TOML`)

`llama-ctl` supports custom themes for the CLI, `fzf`, and the TUI monitor (`llm_metrics.py` / `llama-ctl monitor`) exclusively in **TOML** format (`.toml`).
The TUI monitor automatically reads the active theme from `<LLAMA_DIR>/llama-ctl.theme` (default `~/.llama/llama-ctl.theme`, or accepts `metrics --theme <name>`), builds a matching Textual theme from `[cli]` + `[fzf]`, colors `plotext` curves, and uses the `[style]` bullets. Selecting `terminal.toml` (`none`) activates Textual's `ansi-dark` theme to inherit your terminal palette.

## Commands

```fish
llama-ctl theme                  # Interactive fzf picker with palette preview
llama-ctl theme ls               # List built-in and user themes
llama-ctl theme catppuccin-mocha # Apply and save a theme in ~/.llama/llama-ctl.theme
llama-ctl theme ~/my-theme.toml  # Apply a standalone .toml file
```

## Theme Locations

- **Built-in:** `themes/` (`terminal.toml` / alias `none` to inherit your terminal colors, `tokyo-night.toml`, `catppuccin-mocha.toml`, `one-dark-pro.toml`, `gruvbox-dark.toml`, `nord.toml`, `dracula.toml`).
- **User:** `~/.llama/themes/*.toml` (takes precedence over built-in themes with the same name).

## Example TOML (`~/.llama/themes/my-theme.toml`)

```toml
name = "my-theme"
description = "Custom dark palette"

[cli]
cyan = "#7dcfff"
blue = "#7aa2f7"
magenta = "#bb9af7"
green = "#9ece6a"
yellow = "#e0af68"
red = "#f7768e"
white = "#c0caf5"
muted = "#565f89"

[fzf]
bg_plus = "#24283b"
fg = "#c0caf5"
fg_plus = "#ffffff"
hl = "#7dcfff"
hl_plus = "#7dcfff:bold"
border = "#565f89"
label = "#7aa2f7:bold"
header = "#a9b1d6"
prompt = "#bb9af7:bold"
pointer = "#7dcfff:bold"
marker = "#9ece6a:bold"
info = "#565f89"
separator = "#3b4261"
gutter = "#1f2335"
preview_border = "#565f89"
preview_label = "#9ece6a:bold"
footer = "#565f89"

[style]
border = "rounded"
pointer = "▶"
marker = "✓"
scrollbar = "▌"
separator = "─"
bullet = "•"
sub_bullet = "◦"
section_bullet = "◆"
```

### Bullets per Built-in Theme

Each theme defines its own typographic bullets under `[style]` (`section_bullet`, `bullet`, `sub_bullet`) used across menus, prompts, previews, and the TUI monitor:

| Theme | `section_bullet` | `bullet` | `sub_bullet` |
| :--- | :---: | :---: | :---: |
| `tokyo-night` | `◆` | `•` | `◦` |
| `catppuccin-mocha` | `◈` | `●` | `○` |
| `dracula` | `▸` | `◆` | `◇` |
| `gruvbox-dark` | `■` | `▪` | `▫` |
| `nord` | `◇` | `◦` | `·` |
| `one-dark-pro` | `▪` | `▸` | `▹` |
| `terminal` | `▪` | `•` | `◦` |

Any omitted field falls back to `tokyo-night` defaults.
