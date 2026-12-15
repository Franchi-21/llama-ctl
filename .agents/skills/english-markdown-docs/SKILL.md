---
name: english-markdown-docs
description: Use when editing README.md, docs/*.md, CONTRIBUTING.md, AGENTS.md, or when code changes add or alter CLI commands, flags, environment variables, profiles, themes, monitor tabs, Docker behavior, installer behavior, or test layout in llama-ctl. Keeps English Markdown docs synced with code.
---

# English Markdown Docs

Write project docs in concise, direct English using tables and short examples, matching existing files.

## Source of Truth

Verify claims against code, not memory:

- CLI commands/options: `llama-ctl.fish`, `lib/ui/help.fish`
- Completions and bilingual strings: `completions/llama-ctl.fish`, `lib/i18n.fish`
- Defaults/env/config: `lib/config.fish`, `.env.example`, `docker-compose.yml`, `lib/docker.fish`
- Profiles: `lib/profiles.fish`, `lib/state_toml.py`
- Themes: `lib/theme.fish`, `lib/theme/loader.py`, `themes/*.toml`
- Monitor/benchmark: `llm_metrics.py`
- Installer: `install.sh`

## Sync Checklist

- Commands/flags changed: update `README.md` Main Commands and `docs/` for the matching area.
- Env var/default/Docker file changed: update `docs/docker.md` and `.env.example` references.
- Profile commands/schema changed: update `docs/profiles.md`.
- Tuning params, monitor tabs, benchmark behavior changed: update `docs/tuning-and-flags.md`.
- Theme format, locations, aliases, bullets changed: update `docs/themes.md` and theme tables.
- Project layout, tests, coding rules, or branch/PR rules changed: update `CONTRIBUTING.md`; keep `.agents/AGENTS.md` accurate.
- New/renamed paths: fix links and tables in `README.md`, `docs/`, and `CONTRIBUTING.md`.

## Rules

- Keep docs English. Do not duplicate large sections; link to the specific `docs/*.md` file.
- Include exact command names, flags, defaults, aliases, paths, and filenames.
- Remove or correct stale claims instead of leaving contradictions.
- Keep `.env` secrets out of docs; use `.env.example` placeholders only.
