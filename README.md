# llama-ctl

Minimalist CLI & TUI monitor for running local GGUF models with `llama.cpp` in Docker (**ROCm** / **Vulkan**).
All parameters are configured interactively via `llama-ctl tune` (5 categories + `Ctrl+F` search) and stored in TOML profiles.

## Supported OS

- **CachyOS / Arch Linux** (`pacman`)

## Dependencies

Installed automatically by `./install.sh` on CachyOS / Arch Linux:

| Layer | Packages | Purpose |
| :--- | :--- | :--- |
| **System (`pacman`)** | `fish`, `fzf`, `docker`, `docker-compose`, `python`, `python-pip`, `curl`, `fd` | CLI runtime, interactive menus, Docker orchestration, healthchecks, fast GGUF discovery. |
| **Python (TUI Monitor)** | `rich`, `psutil`, `textual`, `textual-plotext` | 6-tab live monitor (`monitor/` package, entry point `llm_metrics.py`) and HTTP micro-benchmark. |
| **Python (CLI Helpers)** | Stdlib only (`tomllib`, `struct`) | Profile/state TOML I/O (`lib/state_toml.py`) and TOML themes (`lib/theme/loader.py`). |
| **GPU Runtime** | `/dev/kfd` + `/dev/dri` (**ROCm**) or `/dev/dri` (**Vulkan**) | Hardware acceleration inside `ghcr.io/ggml-org/llama.cpp:server-{rocm,vulkan}`. |

## Quick Install

```bash
git clone https://github.com/Franchi-21/llama-ctl.git
cd llama-ctl
chmod +x install.sh
./install.sh
```

The installer:
1. Prompts for language (**English** default / Español) and saves it to `<LLAMA_DIR>/llama-ctl.lang`.
2. Checks and installs missing CachyOS / Arch system packages (`pacman`) and Python TUI packages (`pip --user`), and offers to enable `docker.service`.
3. Prompts for your destination folder (default `$HOME/.llama/models`), checks existing folders, creates the full base structure (`models/{vision_models,mtps}`, `profiles/`, `themes/`, `ngram-cache/`), and persists `LLAMA_DIR`, `MODELS_DIR`, and `NGRAM_CACHE_DIR` in `.env`.
4. Links `llama-ctl` and `metrics` into `~/.local/bin/` and installs bilingual Fish completions.

Non-interactive flags:

```bash
./install.sh --lang en --models-dir ~/.llama/models --yes   # default layout
./install.sh --lang en --dir /path/to/data --yes            # custom base folder
./install.sh --dry-run --skip-deps --yes                    # preview only
```

## Main Commands

```fish
llama-ctl                    # Start last saved state (.last_state.toml)
llama-ctl up [--no-monitor]  # Explicit start; skip auto-launching TUI monitor
llama-ctl tune               # Interactive 5-category config menu (Ctrl+F global search)
llama-ctl load [name]        # Load a saved TOML profile and start
llama-ctl edit [name]        # Edit a profile interactively
llama-ctl copy [src] [dst|N] # Clone a profile to a name or sequentially
llama-ctl profiles           # List saved profiles
llama-ctl profile <subcmd>   # Manage profiles: ls | show | save | load | edit | copy | rm
llama-ctl monitor            # 6-tab TUI monitor (VRAM, tok/s, slots, logs, bench)
llama-ctl bench [live|native] # Live HTTP or native llama-bench benchmark
llama-ctl status | logs | restart | stop | rm | down | update
llama-ctl lang [es|en]       # Switch CLI & monitor language
llama-ctl theme [name|file.toml|ls] # Switch TOML visual theme
llama-ctl help [command]     # Show general or per-command help
```

## Docs

- [Docker Setup & Configuration (`docs/docker.md`)](docs/docker.md)
- [Profiles (`docs/profiles.md`)](docs/profiles.md)
- [Tuning & Monitor (`docs/tuning-and-flags.md`)](docs/tuning-and-flags.md)
- [TOML Themes (`docs/themes.md`)](docs/themes.md)
- [Contributing (`CONTRIBUTING.md`)](CONTRIBUTING.md)

## Tests

Zero external dependencies (`unittest` stdlib + `fish` / `bash`):

```bash
python3 -m unittest discover -s tests -v
```

| Suite | Covers |
| :--- | :--- |
| `tests/test_syntax_and_assets.py` | `fish -n`, `bash -n`, `py_compile`, built-in `themes/*.toml` + `loader.py`, and Docker config structure. |
| `tests/test_python_modules.py` | `state_toml.py` TOML round-trip/clone, `theme/loader.py` fallbacks/errors, and `llm_metrics.py` / `monitor/` (LLAMA_DIR, themes, lang, GGUF metadata, Prometheus, memory breakdown). |
| `tests/test_fish_units.py` | Isolated unit tests for `i18n`, `parsers`, `models` (split GGUF, MoE, GGUF header), `theme`, `profiles`, and `docker` override/router generation. |
| `tests/test_cli_e2e.py` | End-to-end `llama-ctl.fish` commands (`help`, `lang`, `theme`, `profiles`, Docker lifecycle with stubs) and `install.sh` (`--dry-run` and custom `--dir`). |
