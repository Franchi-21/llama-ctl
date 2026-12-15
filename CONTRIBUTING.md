# Contributing to `llama-ctl`

Contributions, bug fixes, themes, and documentation improvements are welcome. Keep changes focused, minimal, and tested before opening a pull request.

## Environment & Setup

- **Target OS:** CachyOS / Arch Linux (`pacman`).
- **Tools:** `fish`, `python3`, `docker`, `docker compose`, `fzf`, `curl`.
- Test the installer safely without modifying your host setup:

```bash
./install.sh --dry-run --skip-deps --yes
./install.sh --skip-deps --dir /tmp/llama-test --yes
```

## Project Structure

| Path | Responsibility |
| :--- | :--- |
| `llama-ctl.fish` | CLI entrypoint and command dispatch. |
| `lib/` | Modular Fish libraries (`config`, `docker`, `i18n`, `models`, `parsers`, `profiles`, `theme`, `ui`) and Python TOML helpers (`state_toml.py`, `theme/loader.py`). |
| `llm_metrics.py` | Thin entry point for the `monitor/` package. |
| `monitor/` | 6-tab Textual + `plotext` TUI monitor and live HTTP benchmark modules (`theme`, `formatting`, `parsers`, `hardware`, `memory`, `benchmark`, `collector`, `panels`, `tui`, `cli`). |
| `completions/llama-ctl.fish` | Dynamic bilingual Fish shell completions. |
| `themes/*.toml` | Built-in visual themes (TOML format only). |
| `install.sh` | CachyOS / Arch Linux installer. |
| `docs/` | User and Docker documentation (English). |
| `tests/` | Stdlib `unittest` suite covering Fish, Python, TOML, Docker assets, and `install.sh`. |
| `.agents/` | Repository agent instructions (`AGENTS.md`) and skills for branch/PR workflow and English Markdown docs. |

## Coding & Style Guidelines

- **Fish (`*.fish`):** must pass `fish -n`. Wrap all user-facing strings with `t "es" "en"` for bilingual support.
- **Python helpers (`lib/state_toml.py`, `lib/theme/loader.py`):** stdlib only (`tomllib`, `os`, `sys`). `llm_metrics.py` uses only declared deps (`rich`, `psutil`, `textual`, `textual-plotext`).
- **TOML files:** themes must be valid `.toml` with `name`, `[cli]`, `[fzf]`, and `[style]`, passing `lib/theme/loader.py --env` and `--preview`.
- **Docs:** written in concise, direct English using tables and short examples. Update relevant files in `docs/` and `README.md` when adding or changing commands, flags, environment variables, profile fields, themes, monitor tabs, Docker behavior, install flow, or test layout. Follow `.agents/skills/english-markdown-docs/SKILL.md`.

## Testing Requirements

Run the full test suite before opening a PR (all tests must pass):

```bash
python3 -m unittest discover -s tests -v
```

Add or update tests under `tests/` whenever you change parsers, CLI subcommands, Python helpers, or `install.sh`.

## Branch, Commit & PR Guidelines

Follow `.agents/skills/branch-pr-workflow/SKILL.md`.

- **Branching:** create a feature or fix branch from `main` (`feat/<topic>`, `fix/<topic>`, `docs/<topic>`, `refactor/<topic>`, `test/<topic>`, `chore/<topic>`).
- **Scope:** one branch/PR does one thing. Do not mix unrelated features, fixes, or cleanup.
- **Commit limit:** maximum 5 commits per branch. Squash/amend before exceeding; split remaining work into another branch/PR.
- **Commits:** use Conventional Commits (`feat:`, `fix:`, `docs:`, `refactor:`, `test:`, `chore:`).
- **PR Checklist:**
  - Small, focused diff with a clear summary of *what* changed and *why*.
  - `python3 -m unittest discover -s tests -v` passes locally.
  - Bilingual strings (`t "es" "en"`), Fish completions, `lib/ui/help.fish`, and docs (`README.md` + affected `docs/*.md`) updated if CLI or behavior changed.
  - No runtime or local files committed (`.env`, `.last_state.toml`, `docker-compose.override.yml`, `router-presets.ini`).

## Reporting Issues

Include your distro, `fish` and `docker` versions, GPU + backend (`rocm` or `vulkan`), the exact command run, and the relevant output or logs.
