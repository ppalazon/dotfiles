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

- Use `#!/usr/bin/env bash` as the shebang (repo convention is being normalized to this from `#!/bin/bash`).
- Always start bash scripts with `set -euo pipefail` on the first line after the shebang.
- Two-space indentation, no tabs.
- Keep scripts POSIX-portable where reasonable; prefer `[[ ... ]]` for tests.
- Use emoji status markers in `echo` output (e.g. `✅`, `⚠️`, `🏠`) for user-facing progress.
- Every script must pass `shellcheck` (installed). Verify new/edited scripts with `shellcheck <file>`.
- New scripts must be executable (`chmod +x`).
- Completions live in `scripts/.bash_completions.d/`.
- Python scripts use `#!/usr/bin/env python3` and `argparse` for CLI parsing.

## Documentation (mkdocs)

- Documentation is agent-authored and request-driven. Write or revise docs only when the user requests documentation work.
- If a code change invalidates an existing article, report the affected page and behavior without silently editing it.
- Read the `technical-writing` skill before drafting documentation and `reviewing-technical-prose` before delivering it.
- Write workstation workflow articles: one real task per page, organized around the user's goal rather than individual tools or config files.
- Start with the outcome and entry point: the command, keybinding, or event that starts the workflow.
- Cover prerequisites, actions, tool handoffs, persistent state, and the observable result. Include verification and recovery for relevant failure paths.
- Use direct, schematic English: short sentences, descriptive headings, numbered actions, and exact commands or keybindings. Omit filler and closing summaries.
- Use Mermaid diagrams for branching workflows, interactions between tools, or state transitions. Use numbered lists for simple linear procedures.
- Keep diagrams in `mermaid` fences supported by `pymdownx.superfences`. Let diagrams show the flow and prose explain constraints; avoid duplicating each step.
- Ground prose and diagram arrows in the actual configs and scripts. Link to source paths; label unknowns instead of inventing behavior or motives.
- Extend an existing article when it owns the workflow. Link to shared details instead of maintaining duplicate explanations or per-config inventories.
- Docs live in `docs/`, built with `mkdocs material` to `site/` (gitignored build output).
- When adding or renaming a doc page, update the `nav:` section in `mkdocs.yml` in the same change.
- Verify documentation changes with `mkdocs build` before finishing.

## Verification

- Config files are YAML/JSON/toml — keep them syntactically valid and alphabetized where the tooling expects it (e.g. mkdocs nav).
- After any repo change, run `./scripts/bin/sh/dotfiles-stow` if it affects `$HOME` symlinks.
