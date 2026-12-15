---
name: branch-pr-workflow
description: Use whenever creating, switching, rebasing, or cleaning branches; committing; pushing; opening, updating, or reviewing pull requests; or deciding change scope in llama-ctl. Enforces single-purpose branches, no mixed features, and at most 5 commits per branch.
---

# Branch & PR Workflow

## Scope

- One branch = one feature, fix, refactor, docs change, or chore. Never mix unrelated features or fixes.
- If you discover extra work, leave it out of the branch and handle it in a separate branch/PR.
- Branch from `main` with a Conventional name: `feat/<topic>`, `fix/<topic>`, `docs/<topic>`, `refactor/<topic>`, `test/<topic>`, `chore/<topic>`.
- Use Conventional Commits (`feat:`, `fix:`, `docs:`, `refactor:`, `test:`, `chore:`).

## Commit Limit

- Maximum 5 commits per branch.
- Before reaching the limit, combine related commits by amending/squashing or reorganizing into fewer coherent commits.
- If the work cannot fit in 5 focused commits, split it: trim scope or move the remaining work to another branch/PR.
- Never exceed 5 commits on a branch/PR.

## Before Opening or Updating a PR

1. Confirm the branch contains only the stated change and has at most 5 commits (`git log --oneline main..HEAD`).
2. Run `python3 -m unittest discover -s tests -v` and fix failures.
3. Check docs sync: changed CLI commands/flags/env vars/profile fields/themes/monitor tabs/Docker/install/test layout must be reflected in `README.md` and the relevant `docs/*.md` (and `CONTRIBUTING.md` when workflow/layout changes).
4. If CLI behavior changed, update bilingual `t "es" "en"` strings, `lib/ui/help.fish`, and `completions/llama-ctl.fish`.
5. Verify runtime/local files are not staged or committed: `.env`, `.last_state.toml`, `docker-compose.override.yml`, `router-presets.ini`.
6. Push the branch and open/update the PR with a concise summary of what changed and why, test results, and docs updated.

## Guardrails

- Do not include unrelated cleanup in a feature PR.
- Do not force-push shared branches without explicit user approval.
- Do not merge unless asked.
