# AGENTS.md — llama-ctl Architecture Map

Fish CLI/TUI. Configure, launch, monitor `llama.cpp` (`llama-server`) in Docker. CachyOS / Arch Linux. Fish owns CLI + interactive UI. Small stdlib-only Python helpers handle TOML I/O + themes. `llm_metrics.py` separate Textual TUI monitor.

## Directory Map

| Path | Contents |
| :--- | :--- |
| `llama-ctl.fish` | CLI entrypoint. Sources `lib/*.fish`. Parses global flags + subcommands (`up`, `tune`, `load`, `profile`, `monitor`, `bench`, `lang`, `theme`, ...). Dispatches to library functions. |
| `lib/` | Modular Fish libraries sourced by CLI, plus two standalone Python TOML helpers. Most shared logic. |
| `lib/ui/` | Fish files for interactive terminal UI: visual primitives/fzf wrappers, bilingual parameter explanations, fzf selectors, `tune` menu + submenus/quick search, help text. Loaded via `lib/ui.fish`. |
| `lib/theme/` | Theme subsystem: `loader.py` (stdlib TOML theme parser, `--env` + `--preview` output), `ui.fish` (theme listing + interactive fzf picker). Fish-side theme state/apply logic: `lib/theme.fish`. |
| `monitor/` | Python package backing `llm_metrics.py`: `theme.py` (TOML theme/lang state), `formatting.py` (Rich colors/bars/units), `parsers.py` (state TOML, HTTP, Prometheus, GGUF, Docker helper), `hardware.py` (GPU/CPU/RAM/disk/process telemetry), `memory.py` (llama-server VRAM/RAM buffer breakdown), `benchmark.py` (live HTTP benchmark), `collector.py` (metrics snapshots/history), `panels.py` (Rich panels), `tui.py` (Textual app), `cli.py` (args + entry point), `constants.py`. |
| `tests/` | Stdlib `unittest` suite: syntax/asset checks, Fish unit tests, Python module tests, end-to-end CLI/installer tests with stubbed `docker`/`curl`. Run: `python3 -m unittest discover -s tests -v`. |
| `docs/` | User docs beyond `README.md` overview: Docker setup, profiles, tuning/monitor flags, themes. Sync when CLI behavior changes. |
| `themes/` | Built-in visual themes, TOML files (`[cli]`, `[fzf]`, `[style]` sections). User themes in `<LLAMA_DIR>/themes/`; override same-named built-ins. |
| `completions/` | Dynamic bilingual Fish completion for `llama-ctl` (`llama-ctl.fish`). Installed by `install.sh`. |
| `.agents/` | Repo agent instructions (this file) + skills (`skills/branch-pr-workflow`, `skills/english-markdown-docs`). |

## `lib/` File Responsibilities

| File | Responsibility |
| :--- | :--- |
| `lib/config.fish` | Global config + paths: `SCRIPT_DIR`, Docker/Compose file paths, `LLAMA_DIR` resolution (env, `.env`, default `~/.llama`), `models/`, `profiles/`, `themes/`, `ngram-cache/`, GPU VRAM detection, state load/save helpers. |
| `lib/docker.fish` | Largest module. Container config loading, effective value resolution, recreation checks, router preset generation (`router-presets.ini`), Compose override generation, Compose execution, container lifecycle (`status`, `logs`, `stop`, `down`, health wait). |
| `lib/i18n.fish` | Spanish/English localization: `t "es" "en"`, language preference persistence (`llama-ctl.lang`), language normalization, interactive language picker. |
| `lib/models.fish` | GGUF discovery + validation in `models/`: split-shard grouping, MoE detection, vision (`vision_models/`) + MTP (`mtps/`) model resolution, model display names, file sizing. |
| `lib/parsers.fish` | Input/parameter parsers: booleans, ints/floats, `auto` values, thinking modes, context/GPU-layer values, backend, KV cache types/pairs, n-gram cache files. |
| `lib/profiles.fish` | Named TOML profiles in `profiles/`: validation, listing/previews, interactive selection, save/load/delete, sequential + counted cloning. |
| `lib/theme.fish` | Fish-side theme manager: resolves theme specs to TOML files, applies CLI/fzf styling, persists active theme to `llama-ctl.theme`, initializes defaults. |
| `lib/ui.fish` | Thin loader. Sources every module in `lib/ui/`. |
| `lib/state_toml.py` | Stdlib-only CLI helper. Read/get/write/clone flat TOML state + profiles via fixed schema. Invoked from Fish. Outputs shell-friendly values. |
| `lib/ui/core.fish` | Visual primitives (banners, dividers, key/value lines), fullscreen fzf wrapper, custom-value prompts, model/vision lookup helpers, base menus. |
| `lib/ui/explanations.fish` | Bilingual (ES/EN) descriptions of every `llama.cpp` parameter + practical VRAM/RAM/speed/quality impact. Keyed by parameter kind. |
| `lib/ui/selectors.fish` | Interactive fzf selectors: presets, models, vision projectors, MTP drafts, context, GPU layers, MoE, thinking, batch, KV cache, etc. |
| `lib/ui/tune.fish` | `tune` menu: parameter dispatch, category submenus, `Ctrl+F` global quick search, profile actions inside tune. |
| `lib/ui/help.fish` | General usage + per-command help output, bilingual. |
| `lib/theme/loader.py` | Stdlib-only TOML theme loader/validator with fallback defaults. Emits env/shell assignments or preview rendering. |
| `lib/theme/ui.fish` | Lists built-in + user themes. Drives interactive theme picker. |

## Root Files

| File | Purpose |
| :--- | :--- |
| `llm_metrics.py` | Thin executable entry point for the `monitor/` package: Textual + `textual-plotext` TUI monitor with 6 tabs, GGUF metadata, Prometheus parsing, theme/language integration, and `llama-ctl bench`. |
| `install.sh` | Bash installer for CachyOS / Arch: installs packages + Python TUI deps, creates data directory layout, writes `.env`, links executables into `~/.local/bin`, installs completions. Flags: `--dry-run`, `--skip-deps`, `--dir`, `--lang`, `--yes`. |
| `docker-compose.yml` | Tracked base service definition (`llm` / container `IA-Local`): GPU devices, groups, volumes, localhost port binding, healthcheck. |
| `docker-compose.override.yml` | **Generated (gitignored)** each launch from active settings. Carries `LLAMA_ARG_*` env vars, GPU tuning flags, command args. |
| `.env.example` | Tracked template of host environment variables. `.env` local + gitignored (written by `install.sh` or copied manually). |
| `.last_state.toml` | **Generated (gitignored)** snapshot of last loaded launch state. Read by bare `llama-ctl` / `up` with no profile. |
| `router-presets.ini` | **Generated (gitignored)** when Router Mode enabled. Mounted read-only in container for multi-model switching. |
| `README.md` | High-level project overview, install, commands, docs index, test suite summary. |
| `CONTRIBUTING.md` | Contribution rules, style constraints, testing requirements, branch/commit/PR guidelines. |
| `LICENSE` | Project license. |

## Runtime Data Layout (`<LLAMA_DIR>`, default `~/.llama`, not in repo)

| Path | Contents |
| :--- | :--- |
| `models/` | GGUF models (including split shards + subfolders), `vision_models/` (mmproj), `mtps/` (MTP draft models). |
| `profiles/` | Named `*.toml` profiles. Full launch config + metadata. |
| `themes/` | User TOML themes. Override built-in themes by name. |
| `ngram-cache/` | Persistent n-gram lookup caches mounted into container. |
| `llama-ctl.lang` / `llama-ctl.theme` | Persisted language + active theme preferences. |

## Data Flow / Key Conventions

- **Startup chain:** `llama-ctl.fish` sources `lib/config.fish` → `i18n.fish` → `theme.fish` → `parsers.fish` → `models.fish` → `docker.fish` → `profiles.fish` → `ui.fish` (which sources `lib/ui/*`). Order matters: later files use variables/functions from earlier files.
- **Configuration flow:** interactive `tune`/`edit` → effective values (`REQUESTED_*` / `EFFECTIVE_*`) → `write_compose_override` → `run_compose`. Optional save to profile or `.last_state.toml`. TOML reads/writes go through `lib/state_toml.py` + `lib/theme/loader.py`. Fish never parses TOML.
- **Bilingual rule:** every user-facing string uses `t "es" "en"`. `llm_metrics.py` mirrors with `tr(es, en)` + `detect_lang`.
- **Generated vs tracked:** never commit `.env`, `.last_state.toml`, `docker-compose.override.yml`, `router-presets.ini`, `__pycache__/`, `*.log`, `*.tmp`.
- **Style constraints:** Fish must pass `fish -n`. Python helpers under `lib/` stdlib-only. `llm_metrics.py` uses only declared TUI deps. Themes valid TOML accepted by `loader.py --env`/`--preview`.
