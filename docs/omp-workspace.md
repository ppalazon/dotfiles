# Work on one project with OMP

Run `omp-workspace` inside a project directory to start OMP in a sandbox that sees one project and a read-only system, plus your Git configuration and gpg-agent socket, mounted read-only. The sandbox holds no provider credentials. It reaches the models through a gateway that runs on the host.

```bash
cd <project>
omp-workspace
```

The launcher is [`~/bin/py/omp-workspace`](https://github.com/ppalazon/dotfiles/blob/HEAD/scripts/bin/py/omp-workspace). It starts `omp` under Bubblewrap with a fixed environment, the curated configuration in [`~/.config/omp-workspace/`](https://github.com/ppalazon/dotfiles/tree/HEAD/tui/.config/omp-workspace), and a client token for the host gateway. This page calls one project's sandbox plus its saved state a workspace.

## Prerequisites and first run

The launcher needs `omp`, `bwrap`, `curl`, `systemctl`, and `python3` in `/usr/bin`. It stops with a message when one is missing. Run `./scripts/bin/sh/dotfiles-stow` first. It links the configuration and the user services into `$HOME`.

1. Log in to each provider on the host, outside any workspace:

   ```bash
   omp login anthropic
   omp login openai-codex
   ```

2. Run the setup on the host:

   ```bash
   omp-workspace setup
   ```

Setup prints `✅ Workspace gateway ready for anthropic/claude-sonnet-5-5, openai-codex/gpt-6.1-sol; token retained on repeated setup.` when it succeeds. Repeating the setup keeps the existing token.

| Command | Effect |
|---|---|
| `omp-workspace setup` | Creates the client token and the model grant, then starts the gateway and waits up to 10 seconds for it. |
| `omp-workspace [OMP_ARGUMENTS...]` | Starts the gateway when it is not running, then runs OMP in the sandbox. The arguments reach `omp` unchanged. |
| `omp-workspace shell [COMMAND...]` | Runs the command in the same sandbox, or Bash when you give none. It does not start the gateway, and it works without a token. |

## Sandbox and launcher behavior

The launcher checks the prerequisites, the project path, the configuration, and the client token before it starts the sandbox. Any failed check ends the run with exit code 1 and a message that names the fix.

```mermaid
flowchart TD
  A["omp-workspace in a project"] --> B{"Prerequisites, project path,<br/>configuration, client token"}
  B -->|fail| X["Exit 1 with a message"]
  B -->|pass| C["Start the gateway service"]
  C --> D{"Gateway lists both models?"}
  D -->|no| X
  D -->|yes| G{"OMP_WORKSPACE_APPA=1?"}
  G -->|no| E["Bubblewrap sandbox"]
  G -->|yes| H["Start the OpenAPPA runtime"]
  H -->|answers| E
  H -->|fails| X
  E --> F["omp with the curated configuration"]
```

### Filesystem, processes, and network

| Item | Access | Notes |
|---|---|---|
| Project directory | read-write | Mounted at its host path. Its parent directories are empty. |
| `_private/` inside the project | empty, read-only | Masks this repository's private directory when the project contains it, as when the project is this repository. |
| `/usr`, `/bin`, `/sbin`, `/lib`, `/lib64` | read-only | The last four are symlinks into `/usr`. |
| `/etc` | read-only files | Generated `passwd` and `group` (user `omp`), `resolv.conf`, and the CA bundle. Nothing else. |
| `/tmp`, `/run` | read-write | Empty tmpfs, discarded on exit. |
| `/home/omp` | read-write, saved | One state directory for each project. |
| `/opt/omp-workspace` | read-only | The curated configuration directory. |
| `/home/omp/.omp/agent/{models.yml,RULES.md,agents,commands,skills}` | read-only | Five entries bound from the curated directory. The rest of `/home/omp` is the writable state. |
| mise data directory | read-only | Mounted at its host path when it exists. Its shims lead `PATH`, and mise never installs tools. |
| `~/.gitconfig`, `~/.config/git/config`, `~/.config/git/identities.conf` | read-only | Each file is mounted at the same path under `/home/omp` when it exists on the host. See [Git configuration and gpg-agent socket](#git-configuration-and-gpg-agent-socket). |
| gpg-agent extra socket | read-only | Mounted at `/home/omp/.gnupg/S.gpg-agent` when the host agent has one. The mount is read-only, but the agent still signs for the sandbox. See [Git configuration and gpg-agent socket](#git-configuration-and-gpg-agent-socket). |
| Processes | isolated | Own PID namespace, all capabilities dropped, nested user namespaces disabled, and the sandbox ends with the launcher. |
| Network | shared with the host | The sandbox uses the host network namespace. |

Run from inside a workspace on 2026-12-16, `mount` showed the `/home/omp`, `/opt/omp-workspace`, and `.omp/agent` mounts, and `grep CapEff /proc/self/status` showed an empty capability set (`CapEff: 0000000000000000`). The Git configuration, agent socket, and guard rows come from reading the launcher. No running workspace showed them.

The state directory is `~/.local/state/omp-workspaces/<sha256 of the project path>/home`. A project at another path gets another state, with its own OMP sessions and databases.

The environment is an allow-list. The sandbox always sets `HOME`, `PATH`, `SHELL`, `TMPDIR`, `LANG`, and seven OMP and telemetry variables. It sets these only when their condition holds:

- The `MISE_*` variables, when the mise data directory exists.
- `OMP_WORKSPACE_GATEWAY_TOKEN`, when the token file exists ([Credential flow](#credential-flow)).
- `OMP_WORKSPACE_HERDR_FD`, when the launcher reports to Herdr ([Herdr status reports](#herdr-status-reports)).
- `GNUPGHOME`, when the launcher mounts the agent socket.
- `OMP_WORKSPACE_APPA_URL`, when the guard is on ([OpenAPPA guard](#openappa-guard)).

It copies only `TERM`, `COLORTERM`, and `TZ` from the host, plus the variables you name in `OMP_WORKSPACE_ENV` ([Forward variables per project](#forward-variables-per-project)). Provider API keys, `SSH_AUTH_SOCK`, proxy settings, `DISPLAY`, and the D-Bus address never enter unless you name them.

### Forward variables per project

To give one project extra variables, such as `RUSTUP_TOOLCHAIN`, list their names in `OMP_WORKSPACE_ENV` in the host shell that launches the workspace. In the project's `.envrc`:

```bash
export RUSTUP_TOOLCHAIN=1.90.0
export OMP_WORKSPACE_ENV="RUSTUP_TOOLCHAIN"
```

Direnv sets both on `cd` after `direnv allow`. You can also pass them inline: `OMP_WORKSPACE_ENV=RUSTUP_TOOLCHAIN RUSTUP_TOOLCHAIN=1.90.0 omp-workspace`. The list is space-separated and works in `shell` mode too.

- The launcher reads the list from the host environment only. A file inside the project cannot add variables.
- A name the host has not set is skipped with a warning.
- The launcher refuses an invalid name and these reserved names: `HOME`, `PATH`, `SHELL`, `TMPDIR`, `TERM`, `LANG`, `COLORTERM`, `TZ`, `GNUPGHOME`, `BASH_ENV`, `ENV`, `IFS`, and anything starting with `LD_`, `MISE_`, `OMP_`, or `PI_`.
- `--workspace-debug` lists the forwarded names and redacts their values.
- The model can read every forwarded variable and the sandbox has network access, so forward a secret only when you accept that.
- Forwarding sets the variable only. A tool must still be installed under the mounted mise data directory to resolve in the sandbox.

### OMP settings

The launcher runs `omp` with `--config /opt/omp-workspace/config.yml`, `--approval-mode yolo`, `--no-extensions`, `--no-judge`, and `--no-spotlight`. Approval mode `yolo` runs every tool call without a prompt, so the sandbox is the only limit on what a command can do.

- Tools: `read`, `edit`, `write`, `bash`, `grep`, `glob`, `eval`, `task`, `wait`, `todo`, `web_search`, `lsp`, `ast_edit`, and `debug`. The `ask` tool joins them only when stdin is a terminal and the arguments do not select print or mode.
- Switched off in [`~/.config/omp-workspace/config.yml`](https://github.com/ppalazon/dotfiles/blob/HEAD/tui/.config/omp-workspace/config.yml): resume, autolearn, browser, computer use, memory, project MCP configuration, marketplace updates, telemetry export, automatic updates, and configuration discovery from other agent tools.
- Models: `anthropic/claude-sonnet-5-5` fills all 12 model roles at `:high`. `openai-codex/gpt-6.1-sol` is enabled but holds no role.

### Rules, skills, commands, and agents

These files come from the repository, so every workspace loads the same set.

- [`~/.config/omp-workspace/RULES.md`](https://github.com/ppalazon/dotfiles/blob/HEAD/tui/.config/omp-workspace/RULES.md) holds instructions on skills, security, Git, development, testing, and documents. The model reads them as instructions. The sandbox enforces few of them. It does not stop a commit without approval, for example.
- [`~/.config/omp-workspace/skills/`](https://github.com/ppalazon/dotfiles/tree/HEAD/tui/.config/omp-workspace/skills) holds the skills that `skills.includeSkills` lists. The set includes these skills for prototyping, research, retrospectives, and planning:
  - `prototype` builds a throwaway prototype to answer a design question.
  - `research` investigates a question against primary sources and writes the findings to a Markdown file in the repository.
  - `writing-for-agents` guides the writing of skills, `AGENTS.md`, and `CLAUDE.md`.
  - `retro` runs a retrospective on a coding session. You invoke it with `/skill:retro`.
  - `wayfinder` plans work too large for one session as a map of decision tickets on the issue tracker. You invoke it with `/skill:wayfinder`.
  - `triage` moves issues and external pull requests through triage states and writes agent-ready briefs. You invoke it with `/skill:triage`.

  `retro`, `wayfinder`, and `triage` set `disable-model-invocation`, so the model never starts them on its own. `wayfinder` and `triage` work through the issue tracker. The sandbox holds no GitHub credential, so they can only reach a local-markdown tracker from inside it.
- [`~/.config/omp-workspace/commands/`](https://github.com/ppalazon/dotfiles/tree/HEAD/tui/.config/omp-workspace/commands) adds `/work`, `/verify`, `/ground-docs`, `/prose-review`, and `/context-doc`.
- [`~/.config/omp-workspace/agents/`](https://github.com/ppalazon/dotfiles/tree/HEAD/tui/.config/omp-workspace/agents) adds the `doc-grounder` and `prose-reviewer` subagents.

### Herdr status reports

In the default mode (not `shell`) and inside a Herdr pane, the launcher stays alive as a supervisor and loads [`~/.config/omp-workspace/extensions/herdr-state.ts`](https://github.com/ppalazon/dotfiles/blob/HEAD/tui/.config/omp-workspace/extensions/herdr-state.ts). The extension writes the agent state (`idle`, `working`, or `blocked`) to a pipe. The launcher validates each line, then reports it to Herdr from the host, and it releases the pane when OMP exits. The launcher drops a line longer than 1024 bytes, a line with an unknown state, and a line whose message is not a string. It replaces non-printable characters in a message with spaces, trims the message, and cuts it to 120 characters.

The completion setting in [`~/.config/herdr/omp-notifications.yml`](https://github.com/ppalazon/dotfiles/blob/HEAD/tui/.config/herdr/omp-notifications.yml) applies to host `omp`, not to the workspace. [`~/.bash.d/herdr-notifications.sh`](https://github.com/ppalazon/dotfiles/blob/HEAD/base/.bash.d/herdr-notifications.sh) adds the file to `PI_CONFIG_FILES` in Herdr panes. The sandbox passes no `PI_CONFIG_FILES` and sets `PI_NO_DESKTOP_NOTIFY=1`. The file's comment says Herdr already notifies on completion through its own OMP integration.

### Git configuration and gpg-agent socket

The launcher mounts the host's global Git configuration and the host gpg-agent's extra socket read-only. It does not mount `~/.gnupg`, a keyring, or an SSH key, and it never starts the agent or reads a key.

**Git configuration.** The launcher looks for `~/.gitconfig`, `~/.config/git/config`, and `~/.config/git/identities.conf`. It mounts each file that exists at the same path under `/home/omp` and resolves the stow symlink first. It stops with `Unsafe Git configuration` when a file is not a regular file owned by you. It stops with `Conflicting workspace mount target` when the workspace state already holds a non-empty file at that path.

The mount covers only those three files. [`~/.config/git/config`](https://github.com/ppalazon/dotfiles/blob/HEAD/editors/.config/git/config) sets `core.hooksPath` and `core.excludesfile` to paths under `~/.config/git/`, which the sandbox does not mount. Inside the workspace the global hooks and the global ignore file are therefore absent, including the global `pre-push` hook that rejects unsigned commits. The hooks directory's own `chain-hooks` comment says `core.hooksPath` hides each repository's own `.git/hooks`, so a repository's own hooks do not run in the workspace either. This page infers that from the comment and did not run a hook in the workspace. The same file sets `user.useConfigOnly`, so Git refuses to commit in a repository that has no `user.name` and `user.email` of its own, unless the mounted configuration supplies them.

**gpg-agent extra socket.** The launcher asks the host `gpgconf --list-dirs agent-extra-socket` for the socket path, with `HOME` set to your host home and `GNUPGHOME` passed through when you set it. It mounts the socket at `/home/omp/.gnupg/S.gpg-agent` and sets `GNUPGHOME=/home/omp/.gnupg` in the sandbox. The [GnuPG manual](https://www.gnupg.org/documentation/manuals/gnupg/Agent-Options.html) describes the extra socket as the way to forward the agent to a remote machine, where `gpg` can use the private keys to decrypt or sign "without exposing the private keys to the remote machine". The sandbox plays the role of that remote machine.

| Condition | Result |
|---|---|
| `/usr/bin/gpgconf` is missing, or `gpgconf` fails or reports no absolute path | Warning on stderr. The launcher starts without the socket. |
| The socket does not exist | Warning on stderr that says to start the agent on the host. The launcher starts without the socket. |
| The path is not a socket, or another user owns it | The launcher stops with `Unsafe gpg-agent socket`. |

The mount is read-only, but a read-only mount does not limit what the agent accepts. Any command in the sandbox can ask the agent to sign, and the agent signs with the keys it holds, including a key whose passphrase it has cached. This page does not describe which keys the host agent offers on the extra socket. The sandbox has no public keyring, and nothing tests that a commit signs from inside a launched workspace. The launcher code builds the mount when the socket exists and starts without it when the socket is absent. That is the only behavior this page describes.

### OpenAPPA guard

The guard is an optional policy layer on tool calls. [OpenAPPA](https://www.openappa.com/) runs as a host service, and an OMP extension in the sandbox sends it every tool call and result. The policy gates flows, not tools: reading web text lowers the session's trust, and publishing needs a trusted session. The guard is off by default. Turn it on for one run with an environment variable. It has no effect in `shell` mode. This page describes OpenAPPA 0.49.0, the version `appa --version` reports on 2026-12-17.

```bash
OMP_WORKSPACE_APPA=1 omp-workspace
```

The guard needs `/usr/bin/appa` on the host. The launcher starts `omp-workspace-appa.service` ([`~/.config/systemd/user/omp-workspace-appa.service`](https://github.com/ppalazon/dotfiles/blob/HEAD/systemd/.config/systemd/user/omp-workspace-appa.service)), which runs `appa runtime` on `127.0.0.1:18787` with [`~/.config/omp-workspace/appa.toml`](https://github.com/ppalazon/dotfiles/blob/HEAD/tui/.config/omp-workspace/appa.toml). It waits up to 10 seconds for `/health` to answer `ok`, then adds `-e /opt/omp-workspace/extensions/appa-guard.ts` to the `omp` arguments and sets `OMP_WORKSPACE_APPA_URL` in the sandbox. Like the gateway, the unit has no `[Install]` section, and the launcher never stops it.

```mermaid
sequenceDiagram
  participant M as Model
  participant X as Guard extension (sandbox)
  participant R as OpenAPPA runtime (host)
  M->>X: Tool call
  X->>R: Call and session trust
  alt Policy allows it
    R-->>X: Allow
    X-->>M: Run the tool
    M->>X: Tool result
    X->>R: Result
    R-->>X: Nothing, or replacement text
  else Policy denies it
    R-->>X: Deny with a reason
    X-->>M: Block the call with the reason
  end
```

**Policy.** `appa.toml` declares each tool the launcher can enable, and the policy comment says a tool it does not declare is refused before it runs. Three groups matter:

| Group | Commands | Effect |
|---|---|---|
| Publishing | `git push`, `git -* push`, and `gh` with `pr`, `issue`, `release`, `api`, `repo`, or `gist` (8 patterns) | Runs only in a trusted session. |
| Web text | `curl`, `wget`, and the `web_search` tool | The session becomes `suspicious` after the call. |
| Everything else | Other shell commands and the local tools | The session keeps its label. |

A session that read web text cannot publish. The policy comment says to start a fresh session to publish. Subagents share the trust of the session that started them. The scenarios in [`tests/appa/`](https://github.com/ppalazon/dotfiles/tree/HEAD/tests/appa) record these outcomes: `git push` in a clean session is allowed. After `curl`, `git push` and `gh pr create` are denied. After `web_search`, `git -C . push` is denied. To replay them from the repository root, run `appa replay --config tui/.config/omp-workspace/appa.toml tests/appa`.

An edit to `appa.toml` reaches the runtime, not the sandbox, and the launcher never stops the runtime. This page does not say whether the runtime re-reads the file while it runs. To be sure an edit applies, run `systemctl --user restart omp-workspace-appa.service`.

**Failure mode.** The extension blocks a call in four cases:

- `OMP_WORKSPACE_APPA_URL` is not set.
- The session did not register with the runtime.
- The `appa hook` command fails or does not answer within 15 seconds.
- The answer is not the expected JSON.

A runtime that is down blocks every tool call, and the guard shows an error at session start.

**Remedy tool.** When the runtime blocks a call, its feedback can name the tool `mcp__appa__execute_remedy_plan`. The extension registers that tool so the model can carry out an offer by id. `appa.toml` does not declare it, so this page does not say how the policy treats a call to it. It also does not say which offers the runtime makes for this policy.

**Limits.**

- The policy matches the command text as written, so an obfuscated command can bypass it (the policy file says this). Only `curl`, `wget`, and `web_search` count as web text. A script that fetches a page does not lower trust.
- The sandbox shares the host network, so any command in it can reach the runtime on port 18787.
- The sandbox holds no GitHub token and no SSH key, so a publishing command should fail there without a credential. If you add one, the policy then also gates publishing.

### Projects the launcher refuses

The launcher exits when the current directory is any of these:

- Exactly `/`, `/tmp`, `/var`, `/opt`, `/mnt`, or `/media`.
- `/etc`, `/usr`, `/proc`, `/sys`, `/dev`, `/run`, `/boot`, `/root`, or anything below them.
- `$HOME` or a parent of it.
- `~/.omp`, `~/.ssh`, `~/.gnupg`, `~/.aws`, `~/.config/omp-workspace`, the mise data directory, or either workspace state directory, including anything below them.
- Anything inside this repository's `_private/`.
- A directory whose Git metadata lies outside it, unless it is a linked worktree (see [Work in a linked worktree](#work-in-a-linked-worktree)): a subdirectory of a repository or a `--separate-git-dir` clone. Use a self-contained clone.

### Work in a linked worktree

Run the launcher from a directory created by `git worktree add`. The launcher binds the repository's Git common directory (for example `<repo>/.git`) read-write at its host path, next to the worktree. Commits, branches, and refs from inside the sandbox then update the main repository.

The launcher accepts the worktree only when all of these hold:

- `.git` in the worktree is a regular file, not a symlink.
- The Git directory is `<common>/worktrees/<name>`, and its `gitdir` file names this worktree's `.git`. A project cannot forge this, so a hostile `.git` file cannot select another repository for the mount.
- The common directory is not in a refused location from the list above.

The main working tree stays unmounted. The sandbox can write refs, objects, and the metadata of every worktree in the common directory.

### Git hooks and config are read-only

In every Git project, the launcher mounts `hooks` and `config` of the Git common directory read-only, on top of the writable project or common directory. A hook written in the sandbox would run on the host when you use Git outside it, so the sandbox cannot write one.

- A Git command that rewrites `config` inside the sandbox, such as `git branch --set-upstream-to` or `git remote add`, fails. Run it on the host.
- The launcher refuses to start when `hooks` or `config` is a symlink.
- A repository created inside the sandbox after launch, for example by `git init`, has no overlay until the next launch.

## Configure the workspace

The launcher resolves `~/.config/omp-workspace/config.yml` to the repository and mounts that directory. An edit in the repository applies at the next launch, with no new stow run. The exception is `appa.toml`, which the host runtime reads ([OpenAPPA guard](#openappa-guard)). The launcher refuses to start when `config.yml`, `models.yml`, `RULES.md`, `agents`, `commands`, `skills`, or `extensions` is missing or is a symlink inside that directory.

| Goal | Edit in `tui/.config/omp-workspace/` |
|---|---|
| Change OMP settings, model roles, or the skill list | `config.yml` |
| Change the instructions the model loads | `RULES.md` |
| Add a skill | A new directory in `skills/`, and its name in `skills.includeSkills` |
| Add a slash command or a subagent | `commands/<name>.md` or `agents/<name>.md` |
| Point a provider at another endpoint | `models.yml` |
| Grant another model | `MODEL_IDS` in the launcher, see below |
| Change the model that replaces another on a usage limit | `retry` in `config.yml`, see [Fall back to another model on a usage limit](#fall-back-to-another-model-on-a-usage-limit) |
| Change which commands the guard gates | `appa.toml`, then restart the runtime unit, see [OpenAPPA guard](#openappa-guard) |

### Grant another model

The gateway grant lists the models in `MODEL_IDS` inside the launcher. `enabledModels` and `modelRoles` in `config.yml` list them again. The launcher does not compare the two, so edit both.

1. On the host, log in to the provider with `omp login <provider>` when it is new.
2. Add the model id to `MODEL_IDS` in the launcher.
3. Add the id to `enabledModels` in `config.yml`, and set any `modelRoles` that use it.
4. For a new provider prefix, add an entry to `models.yml` with the same `baseUrl`, `apiKey: OMP_WORKSPACE_GATEWAY_TOKEN`, and `transport: pi-native`.
5. Run `omp-workspace setup` on the host. It rewrites the grant, and it waits up to 10 seconds for the gateway to list every id in `MODEL_IDS`.

### Fall back to another model on a usage limit

`retry.fallbackChains` in `config.yml` maps a model to the models that replace it. `config.yml` maps `anthropic/claude-sonnet-5-5` to `openai-codex/gpt-6.1-sol:high`. `retry.fallbackOn: usage-limit` limits the switch to quota windows, spend caps, and exhausted balances. Other provider errors retry the same model. The default `any` switches on every provider error.

OMP returns to the primary model when its cooldown ends (`retry.fallbackRevertPolicy`, default `cooldown-expiry`). The `default: []` entry keeps every model without its own chain free of fallbacks.

A fallback model must be in the gateway grant and have a host login. Both models meet this today. For a third model, follow [Grant another model](#grant-another-model) first. After a switch, the same client token spends the other account's quota. This flow comes from the OMP settings documentation and is untested in the workspace.

### Reset the state of one project

The command deletes the saved sessions and databases of the current project. The project files stay.

```bash
# Destructive: deletes the workspace state of the current directory.
rm -r ~/.local/state/omp-workspaces/"$(printf %s "$(pwd -P)" | sha256sum | cut -d' ' -f1)"
```

### Rotate the client token

Setup refuses to replace a grant whose token hash differs from the token file. To rotate, delete `client.token` and `clients.json` in `~/.local/state/omp-workspace-gateway/`, then run `omp-workspace setup`. This flow comes from reading the launcher source and is untested. The running gateway re-reads `clients.json` while it serves.

## Credential flow

The sandbox receives one secret: a client token for the host gateway. The provider credentials stay in the host's OMP profile. The broker holds them and serves the gateway. Per `omp auth-broker --help`, the broker is the credential vault, and its unit runs it with `--profile default`.

```mermaid
sequenceDiagram
  participant S as Sandbox OMP
  participant G as Gateway 127.0.0.1:14000
  participant B as Broker 127.0.0.1:18765
  participant P as Model provider
  Note over B: Holds the credentials from omp login on the host
  S->>G: Model request with the client token
  G->>G: Match the token hash and the model grant
  G->>B: Resolve provider credentials
  G->>P: Forward the request
  P-->>G: Response
  G-->>S: Response
```

[`~/.config/omp-workspace/models.yml`](https://github.com/ppalazon/dotfiles/blob/HEAD/tui/.config/omp-workspace/models.yml) points the `anthropic` and `openai-codex` providers at the gateway and names `OMP_WORKSPACE_GATEWAY_TOKEN` as their key. The launcher reads the token from the host and sets that variable in the sandbox only.

| Secret | Location | Reader |
|---|---|---|
| Provider credentials | The host OMP profile, filled by `omp login` | The broker service, which serves the gateway |
| Client token | `~/.local/state/omp-workspace-gateway/client.token`, mode 0600, 64 hex characters | The launcher on the host, and the sandbox through its environment |
| Token hash and model grant | `~/.local/state/omp-workspace-gateway/clients.json` | The gateway service, and `omp-workspace setup` on the host |

The gateway keeps only the SHA-256 of the client token. Per `omp auth-gateway --help`, the gateway limits each client token to its own models, so the sandbox's token reaches the models in `MODEL_IDS` and no others.

The exchange between gateway and broker belongs to OMP. The diagram shows the roles that `omp auth-gateway --help` describes: a forward proxy backed by the broker.

The two user services are [`~/.config/systemd/user/omp-workspace-broker.service`](https://github.com/ppalazon/dotfiles/blob/HEAD/systemd/.config/systemd/user/omp-workspace-broker.service) and [`~/.config/systemd/user/omp-workspace-gateway.service`](https://github.com/ppalazon/dotfiles/blob/HEAD/systemd/.config/systemd/user/omp-workspace-gateway.service). The gateway requires the broker. Both bind to `127.0.0.1`, run with `UMask=0077`, and unset the OMP profile, configuration, and broker variables. The units have no `[Install]` section, so nothing starts them at login. The launcher starts them on demand and never stops them.

Two facts limit this protection:

- The sandbox shares the host network, so it can reach both ports. From inside a workspace on 2026-12-16, `curl` without a token got 200 from the gateway's `/healthz` and the broker's `/v1/healthz`, and 401 from `/v1/models` on both services. The launcher never passes the broker token to the sandbox.
- Everything in the sandbox can use the client token. A hostile command can spend your quota on the granted models.

## Setup and launch errors

| Message | Cause | Fix |
|---|---|---|
| `Missing setup; run omp-workspace setup on the host first.` | No `client.token`. | Run `omp-workspace setup` on the host. |
| `Gateway does not advertise <models>; run /usr/bin/omp login <provider> outside the sandbox, then repeat setup.` | The gateway catalog still lacks the model after 10 seconds. The launcher's message points to a missing host login for that provider. | Run the login on the host, then repeat setup. |
| `Port <port> is occupied by another listener` | Another process holds 14000 or 18765 while the service is stopped. | Stop that process yourself. The launcher never kills it. |
| `Unsafe token permissions; run chmod 600 <path>` | The token file mode is not 0600. | Run the `chmod` it prints. |
| `Conflicting clients.json; setup will not overwrite unrelated grants.` | The file holds more than the `workspace` grant, or a hash that differs from the token. | Inspect the file. For a rotation, follow [Rotate the client token](#rotate-the-client-token). |
| `Unsafe workspace selection; cd into one self-contained project, ...` | The directory matches a refused project. | Change into a self-contained clone. |
| `External Git metadata is unsupported ...` | The Git directory lies outside the project and the directory is not a valid linked worktree: a subdirectory of a repository, a separate Git directory, or a worktree whose repository is in a refused location. | Use a self-contained clone, or a worktree of an allowed repository. |
| `Unsafe Git configuration: <path>` or `Unsafe gpg-agent socket: <path>` | The file is not a regular file owned by you, or the path is not a socket owned by you. | Inspect the path. |
| `Unsafe workspace mount target: <path>`, `Unsafe or conflicting file: <path>`, or `Conflicting workspace mount target: <path>` | A mount target in the workspace state is a symlink, a file that is not a regular file or has hard links, or a file or directory that holds content. The messages cover the Git configuration files, the agent socket, and the `.omp/agent` entries. | Inspect the path in the workspace state and remove the conflict yourself. |
| `Missing /usr/bin/appa; ...` | `OMP_WORKSPACE_APPA=1` is set and OpenAPPA is not installed. | Install OpenAPPA on the host, or unset the variable. |
| `Port 18787 is occupied by another listener; ...` | Another process holds the guard port while the service is stopped. | Stop that process yourself. The launcher never kills it. |
| `Could not start omp-workspace-appa.service; ...` | The unit did not start, for example because stow has not linked it. | Run `./scripts/bin/sh/dotfiles-stow`, then read `journalctl --user -u omp-workspace-appa.service`. |
| `The OpenAPPA runtime did not answer; ...` | The runtime did not answer `/health` with `ok` within 10 seconds. | Read `journalctl --user -u omp-workspace-appa.service`. |

## Value and costs of the isolation

With approval prompts off, the sandbox limits what a model-written command can damage. [`tests/omp-workspace.sh`](https://github.com/ppalazon/dotfiles/blob/HEAD/tests/omp-workspace.sh) checks these limits with real Bubblewrap runs on throwaway directories:

- Files outside the project stay unreadable, even through symlinks. The Git configuration files and the agent socket are mounted exceptions, and this test does not cover them.
- Host environment variables, SSH sockets, host PIDs, and the host `~/.ssh` are not visible in the sandbox.
- The system and configuration mounts stay read-only.
- One project's state is invisible to another.
- The launcher refuses unsafe project paths and Git metadata outside the project.
- The `_private/` mask stays empty and read-only.

What the isolation gives:

- A command can write to one project directory and one state directory. Everything else on the filesystem is read-only or discarded on exit. The mounted agent socket also lets a command request signatures from the host agent.
- Provider credentials never enter the sandbox. A leak of the client token exposes two models for as long as the grant exists. [Rotate the client token](#rotate-the-client-token) describes the replacement, which is untested.
- One login on the host serves every project. A project needs no key setup.
- Every workspace loads the same rules, skills, and commands from this repository, and each project keeps its own sessions.

What it costs and where it stops:

- The network is open. The sandbox can fetch from any host and send project contents to any host, and the `web_search` tool is on. By judgment, this is the largest remaining exposure.
- The project directory is writable, including `.git`. `RULES.md` asks the model not to force-push, and not to rewrite history without approval, but the sandbox does not stop a local rewrite.
- The host's SSH agent and SSH keys are not mounted, so the model cannot push over SSH. The Git configuration and the gpg-agent extra socket are mounted. Any command in the sandbox can use the agent to sign with a key it can use ([details](#git-configuration-and-gpg-agent-socket)).
- The [OpenAPPA guard](#openappa-guard) is off unless you set `OMP_WORKSPACE_APPA=1`. When on, it gates 8 publishing command patterns behind a clean session. It does not stop other ways to send data out, and no test of the isolation covers it.
- Beyond the project, the state, and the mounts listed above, the sandbox has only the host's `/usr` tools and the mise tools. A missing mise tool needs `mise install` on the host, because the data directory is read-only.
- The broker and gateway keep running on loopback after the last workspace closes.
- Granting a model means editing the launcher and `config.yml`, with no check between them ([steps](#grant-another-model)).

Running `omp` directly on the host is the alternative. It runs with your full user rights and your credentials. Its approval prompts depend on your host settings, which this page does not describe.

## Reference

| File after stow | Role |
|---|---|
| [`~/bin/py/omp-workspace`](https://github.com/ppalazon/dotfiles/blob/HEAD/scripts/bin/py/omp-workspace) | Launcher: setup, sandbox, gateway start, Herdr relay, Git and gpg-agent mounts, guard start. |
| [`~/.config/omp-workspace/config.yml`](https://github.com/ppalazon/dotfiles/blob/HEAD/tui/.config/omp-workspace/config.yml) | OMP settings, model roles, skill list. |
| [`~/.config/omp-workspace/models.yml`](https://github.com/ppalazon/dotfiles/blob/HEAD/tui/.config/omp-workspace/models.yml) | Provider endpoints and the token variable. |
| [`~/.config/omp-workspace/RULES.md`](https://github.com/ppalazon/dotfiles/blob/HEAD/tui/.config/omp-workspace/RULES.md) | Instructions the model loads. |
| [`~/.config/omp-workspace/skills/`](https://github.com/ppalazon/dotfiles/tree/HEAD/tui/.config/omp-workspace/skills) | Curated skills. |
| [`~/.config/omp-workspace/commands/`](https://github.com/ppalazon/dotfiles/tree/HEAD/tui/.config/omp-workspace/commands) | Slash commands. |
| [`~/.config/omp-workspace/agents/`](https://github.com/ppalazon/dotfiles/tree/HEAD/tui/.config/omp-workspace/agents) | Subagent definitions. |
| [`~/.config/omp-workspace/extensions/herdr-state.ts`](https://github.com/ppalazon/dotfiles/blob/HEAD/tui/.config/omp-workspace/extensions/herdr-state.ts) | Herdr state reporter. |
| [`~/.config/omp-workspace/appa.toml`](https://github.com/ppalazon/dotfiles/blob/HEAD/tui/.config/omp-workspace/appa.toml) | OpenAPPA policy. |
| [`~/.config/omp-workspace/extensions/appa-guard.ts`](https://github.com/ppalazon/dotfiles/blob/HEAD/tui/.config/omp-workspace/extensions/appa-guard.ts) | Guard extension that sends tool calls to the runtime. |
| [`~/.config/systemd/user/omp-workspace-appa.service`](https://github.com/ppalazon/dotfiles/blob/HEAD/systemd/.config/systemd/user/omp-workspace-appa.service) | OpenAPPA runtime service. |
| [`tests/appa/`](https://github.com/ppalazon/dotfiles/tree/HEAD/tests/appa) | Policy scenarios with expected outcomes. |
| [`~/.config/git/config`](https://github.com/ppalazon/dotfiles/blob/HEAD/editors/.config/git/config) | Host Git configuration that the launcher mounts. |
| [`~/.config/herdr/omp-notifications.yml`](https://github.com/ppalazon/dotfiles/blob/HEAD/tui/.config/herdr/omp-notifications.yml) | Completion notification setting for host `omp`. |
| [`~/.bash.d/herdr-notifications.sh`](https://github.com/ppalazon/dotfiles/blob/HEAD/base/.bash.d/herdr-notifications.sh) | Adds the Herdr notification setting to host `omp` in Herdr panes. |
| [`~/.config/systemd/user/omp-workspace-broker.service`](https://github.com/ppalazon/dotfiles/blob/HEAD/systemd/.config/systemd/user/omp-workspace-broker.service) | Credential broker. |
| [`~/.config/systemd/user/omp-workspace-gateway.service`](https://github.com/ppalazon/dotfiles/blob/HEAD/systemd/.config/systemd/user/omp-workspace-gateway.service) | Scoped model gateway. |
| [`tests/omp-workspace.sh`](https://github.com/ppalazon/dotfiles/blob/HEAD/tests/omp-workspace.sh) | Isolation test with real Bubblewrap. |
| [`tests/omp-workspace-reporter.sh`](https://github.com/ppalazon/dotfiles/blob/HEAD/tests/omp-workspace-reporter.sh) | Herdr relay test without Bubblewrap. |

State on the host:

| Path | Content |
|---|---|
| `~/.local/state/omp-workspace-gateway/` | `client.token` and `clients.json`. |
| `~/.local/state/omp-workspaces/<sha256 of project path>/` | One workspace: the `home` directory, plus the generated `passwd` and `group`. |
