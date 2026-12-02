# Workstation reference

Each entry explains why one config decision exists. If a why is wrong or a decision is missing, fix the page.

## Repository

### Stow tree with `--no-folding`

| Where | What | Why | Breaks if |
| ----- | ---- | --- | --------- |
| `AGENTS.md`, `scripts/bin/sh/dotfiles-stow` | Each top-level folder is a stow package that mirrors `$HOME`. `dotfiles-stow` runs `stow -Sv --no-folding` for `base`, `editors`, `tui`, `x11`, `systemd`, `autokey`, `_private`. | Every dotfile lives in one repo while `$HOME` holds symlinks. `--no-folding` makes one symlink per file instead of one per directory. Separate packages can contribute to the same target directory, for example `~/.config`, without overwriting each other. | If raw `stow <pkg>` runs or a package folder is renamed, existing `$HOME` symlinks point at the old paths. A re-stow restores them. |

### `scripts` stowed as a whole directory

| Where | What | Why | Breaks if |
| ----- | ---- | --- | --------- |
| `scripts/bin/sh`, `scripts/bin/py`, `stow -Sv scripts` in `dotfiles-stow` | `stow -Sv scripts` links `scripts/bin` to `~/bin` as a directory. | A new script needs no re-stow, and `~/bin` stays clean of hundreds of symlinks. | If a script is added outside `scripts/bin/sh` or `scripts/bin/py`, it never lands on `$PATH`. |

### `_private` excluded from git and syncthing

| Where | What | Why | Breaks if |
| ----- | ---- | --- | --------- |
| `_private/`, `.gitignore`, `.stignore` | `_private` holds host-private config and never gets committed or synced. | Some machines carry secrets and quirks that must not propagate to other hosts. | If a file leaks into `_private`, it gets committed and synced everywhere. |

## Shell

### `set -euo pipefail` in every script

| Where | What | Why | Breaks if |
| ----- | ---- | --- | --------- |
| Every script in `scripts/bin/sh` (AGENTS.md rule) | `set -euo pipefail` exits on any failing command, unset variable, or failing element of a pipeline. | Scripts fail loudly instead of continuing half-done. This matters when they touch `$HOME` or system state. | If the line is dropped, a failed command lets the script continue with broken assumptions, for example a disconnected monitor. |

### `#!/usr/bin/env bash` shebang

| Where | What | Why | Breaks if |
| ----- | ---- | --- | --------- |
| `AGENTS.md` rule, normalized across `scripts/bin/sh` | `#!/usr/bin/env bash` resolves `bash` through `$PATH`. | The shebang works on systems where `bash` does not sit at `/bin/bash`. | If a script uses the `#!/bin/bash` shebang, the script fails on systems without `/bin/bash`. |

### `taskwarrior-tui` forces nvim

| Where | What | Why | Breaks if |
| ----- | ---- | --- | --------- |
| `base/.bash.d/bash_aliases.sh` alias and `scripts/bin/sh/hud-tasks` | Both set `VISUAL=nvim` and `EDITOR=nvim` for `taskwarrior-tui` only. | The `e` key runs `task edit`, which uses `$VISUAL` before `$EDITOR`. `.bashrc` sets `VISUAL=kate`, so without these settings a GUI editor opens. | If `taskwarrior-tui` starts another way, such as a new launcher, the settings do not apply and `kate` opens. |

### `taskwarrior-tui` theme

| Where | What | Why | Breaks if |
| ----- | ---- | --- | --------- |
| `tui/.config/task/colors.theme`, included by `tui/.config/task/taskrc` | The theme uses ANSI `colorNN` names. The selected row, active context, menu and calendar title use `bold color00 on color04`. Alternate-row shading is off. | ANSI names follow the terminal palette from `wal`, so the theme changes with the wallpaper scheme. Dark text on blue stays readable. `color.alternate` has no palette-safe background. | If `uda.taskwarrior-tui.style.command.error` is set without `style.command`, version 0.27.0 reads the error value as the command style. The command bar then loses its reverse video. |

## GPG

### gpg-agent cache and SSH support

| Where | What | Why | Breaks if |
| ----- | ---- | --- | --------- |
| `base/.gnupg/gpg-agent.conf` and `~/.gnupg/gpg-agent.conf` | `default-cache-ttl 21600` and `max-cache-ttl 43200` set the GPG passphrase cache window. The `-ssh` variants set the same values for SSH, with `enable-ssh-support` and `pinentry-qt`. | `default-cache-ttl 21600` keeps the passphrase cached during a long work session. `max-cache-ttl 43200` forces expiry, so keys are not left loaded overnight. | If `enable-ssh-support` is disabled, `ssh` stops using the agent. Lower TTLs cause repeated prompts mid-session. |

## Display

### `$mod+x` opens the layout picker

| Where | What | Why | Breaks if |
| ----- | ---- | --- | --------- |
| `x11/.config/i3/config:159` and `~/.config/i3/config`, `scripts/bin/sh/monitor-selection` | `monitor-selection` lists `~/.screenlayout/*.sh` in rofi and calls `monitor-init-layout` with the selection. | This switches layouts without touching the i3 config or reopening `arandr`. | If `monitor-selection` drops off `$PATH` or another binding reuses `$mod+x`, the picker stops working. |

### polybar is run by `monitor-init-layout`, not i3

| Where | What | Why | Breaks if |
| ----- | ---- | --- | --------- |
| `x11/.config/i3/config:354` (comment) and `~/.config/i3/config`, `scripts/bin/sh/monitor-init-layout` | i3 does not run polybar. `monitor-init-layout` runs it on every layout load. | The bar must re-place itself for the current output geometry. | If `exec polybar-launcher` is added to i3, polybar runs before the layout applies and can land on the wrong output. |

## Herdr desktop app

### Default keys and interface

| Where | What | Why | Breaks if |
| ----- | ---- | --- | --------- |
| `tui/.config/herdr-app/keys.json` | Herdr-app Linux shortcuts coexist with the Quake terminal and Gitview Linux defaults. | Keep app shortcuts available without terminal prefix bindings. | The mod bindings make this a custom file. New app defaults require manual synchronization. |
| `tui/.config/herdr-app/settings.json` | The app retains its current appearance, zoom, and sound settings. | The TUI file has no explicit theme, font, or sound overrides. | The app settings dialog can change this tracked file. |
| `tui/.config/herdr-app/layouts/main-copy.json` | The desktop uses Gitview for Changes and the shipped mods for Files and pane headers. | Add a Git review panel without editing Herdr's shipped layout. | The clone does not receive upstream layout changes automatically. Gitview needs its installed mods. |

The original TUI configuration remains at `tui/.config/herdr/config.toml`.
The desktop uses `main-copy`; the shipped `main` layout remains unchanged.
The shipped pane header already shows agent labels, and the app already supports Kitty graphics.

The app bindings match [Herdr-app v0.1.16 defaults](https://github.com/herdrdev/herdr-app/blob/v0.1.16/defaults/keys.json).
No Ctrl+B prefix bindings remain; Ctrl+B goes to the terminal program.

The TUI's `onboarding = false` does not configure the desktop welcome screen.
The app's generated welcome state remains unchanged.
`experimental.pane_history = false` has no documented desktop equivalent and is not migrated.
The core's default `restore_screen = false` controls screen restoration, not whether history is saved.

The installed API sources are `~/.config/herdr-app/AGENTS.md` and `herdr.d.ts`, read on 2026-11-20.

The shipped sidebar displays nonzero ahead and behind counts; it hides zero counts.
Git counts compare `HEAD` with its configured upstream using local refs.
The sidebar does not fetch, push, or pull.
Fetch the repository to update its remote-tracking refs.

### Quake terminal

| Where | What | Why | Breaks if |
| ----- | ---- | --- | --------- |
| `tui/.config/herdr-app/mods/quake-terminal/` | A local mod shows a terminal above the layout. It is centered at the top, at 70 percent of the window width and 40 percent of its height. | Use a shell without changing tabs or splits. | The mod requires Herdr's layout overlays and herdr-core. |
| `tui/.config/herdr-app/keys.json` | Alt+T toggles the terminal. The Hide button and a click outside also hide it. | Keep one shortcut available inside terminal programs. | A window-manager binding can intercept the shortcut. |
| `tui/.config/herdr-app/layouts/main-copy.json` | An empty floating block keeps the command controller active. | The shortcut must work while the terminal is hidden. | Layouts without this block cannot receive the toggle command. |

The first opening starts the configured core shell in the focused terminal's current directory.
Without a terminal directory, the mod uses a terminal directory from the selected tab, then the space directory.
Each space has a separate shell, identified by the `quake-terminal.space` core label.
Later openings preserve that shell's directory, history, and running commands.
Hiding returns keyboard focus to the underlying layout.
Changing spaces hides the overlay without stopping its shell.
Exit ends the shell; the next opening starts a new one.

The mod runs `hc` and makes no network requests itself.
Remote spaces pass their machine to `hc run --on`.
The popup stays inside Herdr's window; it is not a desktop-wide terminal.
Herdr popup positioning leaves a small margin around the terminal.
For linked source changes that Herdr does not detect, run `touch -h ~/.config/herdr-app/mods/quake-terminal/main.js`.
After editing the linked key file, run `touch -h ~/.config/herdr-app/keys.json` to reload the shortcuts.
Herdr's config watcher does not watch the key file's target directory in dotfiles.
Change `WIDTH` and `HEIGHT` at the top of `main.js` to resize the terminal.
The exited-shell regression check uses `python3 -m unittest discover -s tests -p test_herdr_quake.py -v`.

### Git review

| Where | What | Why | Breaks if |
| ----- | ---- | --- | --------- |
| `~/.config/herdr-app/mods/gitview*/` | The upstream installer manages nine mods and the `gitview/bin/herdr-gitview` helper outside Stow. | Native lists and diffs use the helper for repository operations. | Copying only the JavaScript files omits the required helper and generated `gitview/config.json`. |
| `tui/.config/herdr-app/layouts/main-copy.json` | The Changes slot shows Gitview. The Files slot and pane headers use Herdr's shipped mods. | Gitview replaces only the Changes panel in the personal layout. | Missing Gitview mods prevent the Changes panel from loading. |
| `tui/.config/herdr-app/keys.json` | Ctrl+Alt+Shift+G toggles the review panel. Ctrl+Alt+G toggles Gitview's separate tab. | Use the upstream Linux defaults without replacing existing bindings. | Another global shortcut or a window-manager binding can intercept these keys. |

The installed release is [herdr-gitview v0.6.0](https://github.com/ChmaraX/herdr-gitview/releases/tag/v0.6.0).
The Linux x86-64 bundle passed its published SHA-256 check.
Gitview reads repository files and runs Git, Herdr commands, and editors.
The mod makes no network requests itself; remote spaces use herdr-core connections.
Stage, discard, and commit controls change the repository.
With nothing staged, Commit first adds changes to the index.
Enter opens the selected file in the editor.

Tracing starts enabled and writes local records under `~/.config/herdr-app/data/gitview/trace/`.
Optional settings use `~/.config/herdr/plugins/config/chmarax.gitview/config.toml`.
Image-cache pruning calls `fs.stat`, which the installed `gpui-kit.d.ts` filesystem API does not document.

The upstream installer replaces changed key and layout files atomically, which removes their Stow symlinks.
After an upgrade, preserve changes in the tracked files and restore the links with the repository's Stow workflow.

### OpenCode agent reporting

| Where | What | Why | Breaks if |
| ----- | ---- | --- | --------- |
| `editors/.config/opencode/herdr-core-tui.js` | The OpenCode TUI sends OSC 7501 state reports with `app=opencode` through `/dev/tty`. | Herdr-core requires program reports to populate the desktop agent list. The managed terminal integration uses a different socket protocol. | Without `HC_TERMINAL_ID`, `HC_TERMINAL_SOCKET`, or a controlling terminal, this integration cannot report. |
| `editors/.config/opencode/tui.jsonc` | Loads the core reporter beside the managed terminal reporter. | Each integration activates only in its own runtime environment. | Existing OpenCode processes need to reopen before they load this plugin. |

The core reporter reads the selected conversation's cached state, permissions, and questions.
It reports working, idle, or blocked and includes the conversation title.
It leaves the managed terminal integration files unchanged.
On Linux, `/dev/tty` avoids server-plugin output capture.

The TUI API matches [OpenCode v1.19.6](https://github.com/anomalyco/opencode/blob/v1.19.6/packages/plugin/src/tui.ts), checked on 2026-11-20.
Regression checks use `python3 -m unittest discover -s tests -p test_opencode_herdr_core.py -v`.
Reopen OpenCode in each existing pane when ready; an unsent draft does not survive reopening.
