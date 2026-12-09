# AGENTS.md

Conventions for the `dotfiles` repository. Every agent working in this repo must follow these rules.

## Repository layout (stow-based)

This repo is a [GNU stow](https://www.gnu.org/software/stow/) tree. Each top-level directory is a stow package that mirrors `$HOME` (e.g. `base/.bashrc` symlinks to `~/.bashrc`).

| Directory | Contents |
| --------- | -------- |
| `base` | Bash configuration (`.bashrc`, `.bash.d/`, `.profile`, gpg-agent, ssh config) |
| `editors` | Editor tooling: `.vimrc`, `.nanorc`, git config, lazygit, pandoc (`.pandoc/` filters + templates) |
| `tui` | Text-based programs: ranger, kitty, taskwarrior, mpd, moc |
| `systemd` | User systemd services (`.config/systemd/user/`) |
| `x11` | X11 / i3 environment: i3, i3blocks, dunst, polybar, picom, rofi, wal, etc. |
| `autokey` | Autokey automation configuration |
| `scripts` | Executable scripts in `scripts/bin/sh` (bash) and `scripts/bin/py` (python) |
| `_private` | Host-private config. **Never** commit, sync, or reference in configs. Ignored via `.gitignore` |

## Stow workflow

- New config files always go in the correct top-level package folder, mirroring the `$HOME` path.
- Apply changes with the repo's own script, never raw `stow`:
  ```bash
  ./scripts/bin/sh/dotfiles-stow
  ```
  It uses `stow -Sv --no-folding <pkg>` for `base`, `editors`, `tui`, `x11`, `systemd`, `autokey`, `_private` and plain `stow -Sv scripts`.
- `scripts` stows whole directories (binaries stay as real files under `~/bin`), not individual symlinks.
- After creating/renaming a file, verify the `$HOME` symlink resolves correctly.
- `_private` is excluded from git and syncthing (`.stignore`). Do not store anything there unless explicitly asked.

## Scripts (`scripts/bin/sh`, `scripts/bin/py`)

- Use `#!/usr/bin/env bash` as the shebang. Normalize `#!/bin/bash` when editing an existing script.
- Always start bash scripts with `set -euo pipefail` on the first line after the shebang.
- Two-space indentation, no tabs.
- Keep scripts POSIX-portable where reasonable; prefer `[[ ... ]]` for tests.
- Use emoji status markers in `echo` output (e.g. `✅`, `⚠️`, `🏠`) for user-facing progress.
- Every script must pass `shellcheck` (installed). Verify new/edited scripts with `shellcheck <file>`.
- Name new scripts in kebab-case and make them executable (`chmod +x`).
- Completions live in `scripts/.bash_completions.d/<name>.bash`.
- Python scripts use `#!/usr/bin/env python3` and `argparse` for CLI parsing. Verify new/edited scripts with `python3 -m py_compile <file>`.

## Pandoc (`editors/.pandoc/`)

- Read neighboring Lua filters before editing. Target the installed Pandoc Lua API; check `pandoc --version` before using version-specific features.
- Check related filters, templates, resources, and defaults when changing a component that references them.
- Validate edited Lua filters with `luac -p <file>` or `lua -e 'assert(loadfile("<file>"))'`.
- Smoke-test changes by rendering a small sample through the affected defaults, filter, or template. A syntax check alone does not verify rendering.

## Documentation (Zensical)

- Documentation is agent-authored and request-driven. Write or revise docs only when the user requests documentation work.
- If a code change invalidates an existing article, report the affected page and behavior without silently editing it.
- Read the `technical-writing` skill before drafting documentation and `reviewing-technical-prose` before delivering it.
- Write workstation workflow articles: one real task per page, organized around the user's goal rather than individual tools or config files.
- Use how-to guides for tasks and reference sections for configuration decisions.
- For reference entries, record **Where** (repo and `$HOME` paths), **What**, **Why**, and **Breaks if**. Mark unsupported rationale as unknown.
- Start with the outcome and entry point: the command, keybinding, or event that starts the workflow.
- Cover prerequisites, actions, tool handoffs, persistent state, and the observable result. Include verification and recovery for relevant failure paths.
- Use direct, schematic English: short sentences, descriptive headings, numbered actions, and exact commands or keybindings. Omit filler and closing summaries.
- Use Mermaid diagrams for branching workflows, interactions between tools, or state transitions. Use numbered lists for simple linear procedures.
- Keep diagrams in `mermaid` fences supported by `pymdownx.superfences`. Let diagrams show the flow and prose explain constraints; avoid duplicating each step.
- Ground prose and diagram arrows in the actual configs and scripts. Link to source paths; label unknowns instead of inventing behavior or motives.
- Extend an existing article when it owns the workflow. Link to shared details instead of maintaining duplicate explanations or per-config inventories.
- Docs live in `docs/`, built with Zensical to `site/` (gitignored build output).
- When adding or renaming a doc page, update `project.nav` in `zensical.toml` in the same change.
- Verify documentation changes with `mise run docs:build` before finishing.

## Verification

- Config files are YAML/JSON/TOML. Keep them syntactically valid and alphabetized where the tooling expects it.
- After any repo change, run `./scripts/bin/sh/dotfiles-stow` if it affects `$HOME` symlinks.
- For structural or bulk changes, review stow placement, symlink resolution, secret leaks, and `_private/` isolation.
- Existing `~/dotfiles` and `$HOME/dotfiles` references are expected. Avoid hardcoded usernames and machine-specific addresses in shared config.
- Report review findings with severity, `path:line`, and a concrete fix. State any verification that could not be completed.
