# Named Profiles (`<LLAMA_DIR>/profiles/`)

Each profile stores the full server configuration in **TOML** format (`<LLAMA_DIR>/profiles/<name>.toml`, default `~/.llama/profiles/`, grouped into `[profile]`, `[model]`, `[speculative]`, `[moe]`, `[vram]`, `[performance]`, `[generation]`, `[server]`) along with an optional description.

## Commands

| Command | Action |
| :--- | :--- |
| `llama-ctl load [name]` | Load and start a profile (opens `fzf` with preview if omitted). |
| `llama-ctl edit [name]` | Open the interactive editor (5 categories, `Ctrl+F` search, description, rename, clone, and direct `.toml` edit). |
| `llama-ctl copy [src] [dst\|N]` | Clone sequentially (`coding` → `coding-1`, `test-01` → `test-02`). Pass a number `N` to create `N` copies at once. |
| `llama-ctl profiles` / `profile ls` | List all saved profiles with summary and description. |
| `llama-ctl profile save [name]` | Save the current active configuration with a name and optional description. |
| `llama-ctl profile show [name]` | Display full details of a profile. |
| `llama-ctl profile rm [name]` | Delete a profile after confirmation. |

## Automatic Integration

- **Post-launch:** when starting or recreating the container with changes in an interactive terminal, `llama-ctl` offers to save the configuration as a profile.
- **Inside `llama-ctl tune`:** load or save profiles directly without leaving the menu.
