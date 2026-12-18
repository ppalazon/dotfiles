# Work on one project with OMP

```bash
cd <project>
omp-workspace
```

Run initial setup below before the first launch. The [launcher](https://github.com/ppalazon/dotfiles/blob/HEAD/scripts/bin/py/omp-workspace) gives the whole assistant a project-only filesystem and a separate process namespace. Ordinary `/usr/bin/omp` remains unprotected and unchanged.

OMP is the installed Pi-derived coding assistant. Its native user discovery uses `.omp/agent`; generic Pi configuration recipes may use different paths. The [workspace configuration](https://github.com/ppalazon/dotfiles/blob/HEAD/tui/.config/omp-workspace/config.yml) keeps the stock system prompt.

## Set up the host

The tested prerequisites are OMP 19.6.1 and Bubblewrap 0.13.1 on Linux with unprivileged user namespaces. Python 3, curl, Git for repository checks, GNU Stow and a running systemd user manager are also needed. The launcher installs nothing.

1. Check the sandbox and assistant versions:

   ```bash
   /usr/bin/omp --version
   /usr/bin/bwrap --version
   ```

2. Apply the repository's Stow packages from `~/dotfiles`:

   ```bash
   ./scripts/bin/sh/dotfiles-stow
   ```

   The scripts package exposes `~/bin/py/omp-workspace`. Keep `~/bin/py` on the host PATH, or use that full path. The sandbox receives only the system PATH.

3. Initialize the scoped model gateway on the host:

   ```bash
   omp-workspace setup
   ```

   Setup creates private client state, reloads the user units, starts the gateway and checks model availability. Repeating setup retains the token. Neither service is enabled at login; normal launches start them on demand.

4. Select a self-contained project and launch:

   ```bash
   cd <project>
   omp-workspace
   ```

The default host profile needs usable Anthropic and OpenAI Codex credentials. Setup and normal startup require both configured models to appear in the gateway catalog, even when you intend to use only one. If setup names a missing provider, follow the login recovery branch below. Provider credentials stay outside the workspace.

## Choose a model

The [configuration](https://github.com/ppalazon/dotfiles/blob/HEAD/tui/.config/omp-workspace/config.yml) enables these models:

| Model | Selector | Configured use |
| --- | --- | --- |
| Claude Sonnet 5.5 | `anthropic/claude-sonnet-5-5` | Default for every chat role and `judge`, with `:high` thinking. |
| GPT-6.1 Sol | `openai-codex/gpt-6.1-sol` | Optional model for the main session. |

Launch with Sonnet using the entry command at the top of this page. To select Sol:

```bash
cd <project>
omp-workspace --model openai-codex/gpt-6.1-sol
```

`--model` selects the main conversation model for that launch. It does not rewrite the stored plan, task or helper-role settings. The configured fallback chain is empty, so Sol is not an automatic fallback for Sonnet.

Both [provider overrides](https://github.com/ppalazon/dotfiles/blob/HEAD/tui/.config/omp-workspace/models.yml) use `pi-native` transport through the same host gateway. Selecting Sol does not expose OpenAI credentials to the workspace.

## Give the assistant a task

Use a direct prompt for a small, clear edit. Use `/work` when you want the persistent workflow applied explicitly:

```text
/work Add --json to the report command. Preserve its existing text output and avoid new dependencies. Acceptance: the existing CLI tests pass, and report --json emits valid JSON for an empty dataset.
```

Project-local instructions remain applicable. The workspace rules ask the agent to discover relevant checks before editing, preserve unrelated work and verify the completed change. Review those instructions before sharing a project.

| Entry point | Use |
| --- | --- |
| `/work <goal and observable acceptance criteria>` | Apply the [workspace rules](https://github.com/ppalazon/dotfiles/blob/HEAD/tui/.config/omp-workspace/RULES.md) to a task. |
| `Alt+Shift+P` | Toggle native plan mode. Approve a plan before substantial cross-cutting changes, exported interfaces, destructive migrations or unresolved material requirements. |
| `/review` | Use OMP's built-in review workflow for the change. |
| `/verify` | Discover and run narrow checks; report failures without concealing them through edits. |
| `/prose-review [file ...]` | Run a fresh-eyes prose review bound to each file's SHA-256 digest. See [Write and review documents](#write-and-review-documents). |
| `/ground-docs [path]` | Start a documentation campaign for an existing system. It presents a plan and waits for your approval before writing. |
| `/skill:tdd <task>` | Explicitly request test-first work. |
| `omp-workspace --continue` | Continue the previous saved session for this workspace. |
| `omp-workspace --resume` | Select a saved session. |
| `/new` | Start a fresh session for an unrelated task. |
| `/handoff` | Generate a handoff for a successor session. |

Use the writing and spec workflows below when they fit the task. Ordinary edits do not require TDD or parallel interface exploration. Instructions improve consistency; model output remains nondeterministic.

The agent may perform ordinary in-project work without tool approvals (`yolo`). The rules reserve commits, pushes, publication, deployment, system-software installation and external-service actions for explicit requests. Those restrictions are behavioral, not OS enforcement. Commits made in the sandbox are unsigned and cannot be pushed from it; see [Commit and sign](#commit-and-sign).

## Choose skills

The [skill allowlist](https://github.com/ppalazon/dotfiles/blob/HEAD/tui/.config/omp-workspace/config.yml) and [vendored files](https://github.com/ppalazon/dotfiles/tree/HEAD/tui/.config/omp-workspace/skills/) define the catalog below. All entries accept `/skill:<name> <task>` and work with either allowed model.

Manual skills require an explicit request. Task-matched skills are available for the agent to load when relevant. Their invocation is not deterministic.

| Skill | Use | Invocation |
| --- | --- | --- |
| `code-review` | Review a change against project standards and its originating spec. Supply a fixed point and configure the project tracker first. | Task-matched |
| `codebase-design` | Design module interfaces, boundaries and test seams. | Task-matched |
| `diagnosing-bugs` | Build a feedback loop for errors, regressions or slowness. | Task-matched |
| `diagramming-processes` | Document behavior, workflows, state transitions and system interactions. | Task-matched |
| `documenting-contracts` | Write API, message and file-format references for callers who integrate with an interface. | Task-matched |
| `documenting-legacy-codebases` | Rebuild documentation from the code of an inherited or under-documented system. | Task-matched |
| `domain-modeling` | Sharpen domain terms and maintain the glossary and ADRs. | Task-matched |
| `frontend-design` | Build or reshape UI. | Task-matched |
| `grill-me` | Interview the user about a plan without recording domain documents. | Manual |
| `grill-with-docs` | Interview the user while recording glossary terms and decisions. | Manual |
| `grilling` | Run the interview used by the two grilling wrappers. | Task-matched |
| `implement` | Implement a ticket or spec with TDD and code review. | Manual |
| `implement-spec` | Orchestrate a spec's ticket graph through implementer subagents. | Manual |
| `oss-publish` | Prepare licenses, public-facing repository files, quality gates and release hygiene. | Task-matched |
| `recording-decisions` | Record a decision already made as an ADR or decision-log entry. | Task-matched |
| `reviewing-technical-prose` | Review technical prose, including the final check before delivery. | Task-matched |
| `setup-matt-pocock-skills` | Configure a project's tracker, triage vocabulary and domain-document layout. | Manual |
| `ste80-humanizer` | Make prose clearer and less formulaic while preserving facts and code. | Task-matched |
| `tdd` | Develop behavior test-first when requested. | Task-matched |
| `technical-writing` | Draft or revise technical documents using evidence and the house style. | Task-matched |
| `to-spec` | Synthesize the current discussion into a spec for the configured tracker. | Manual |
| `to-tickets` | Split a spec into vertical implementation tickets with blocking relationships. | Manual |
| `writing-changelogs` | Write changelog entries and release notes. | Task-matched |
| `writing-design-docs` | Write proposals, RFCs, design docs, specs and migration plans. | Task-matched |
| `writing-issues` | Write epics, stories, tasks, bug reports, spikes and acceptance criteria. | Task-matched |
| `writing-postmortems` | Write postmortems, incident reports and root-cause analyses. | Task-matched |
| `writing-runbooks` | Write runbooks, setup and release procedures, and troubleshooting entries. | Task-matched |

The persistent rules tell the agent to load `technical-writing` before drafting any technical document, then the specialized skill that matches the document type. They also ask for `ste80-humanizer` as the final clarity pass and `reviewing-technical-prose` before delivery. Documentation diagrams use `diagramming-processes` and Mermaid source in Markdown unless the project requires another format. `diagram-design` is not included.

Start a new workspace session after changing the installed catalog. Project skill discovery and the host's other installed skills remain disabled. Playbook references to a "Skill tool" or bare skill commands map to OMP's `read` on `skill://<name>` or `/skill:<name>`.

### Write and review documents

The [technical-writer collection](https://github.com/riekelt/technical-writer) supplies the eleven writing skills in the table above, two agents and two commands:

| Entry | What it does |
| --- | --- |
| `/prose-review [file ...]` | Computes the SHA-256 of each file, dispatches one `prose-reviewer` agent per file and relays the verdicts, most severe first. With no files it reviews changed and untracked Markdown files. It applies no fixes. |
| `/ground-docs [path]` | Surveys a system, presents a documentation plan for your approval, then runs a `doc-grounder` agent per subsystem, each followed by a `prose-reviewer` pass. |
| `prose-reviewer` agent | Reviews a document and never edits it. The verdict is PASS only when nothing above OBS remains. |
| `doc-grounder` agent | Checks one document against the code at HEAD and returns a draft, findings-note lines and unknowns entries. It never edits; the main session writes the files. |

After you change a reviewed file, review it again: an edit voids the verdict bound to the old digest.

The commands and agents were written for Claude Code. In the sandbox, OMP lists both commands, lists both agents in its task tool and loads the supporting files. Running either command end to end is untested, because each makes model calls. The agents' `skills:` field acts as an allowlist of the skills each agent receives. Their `model: sonnet` selector is expected to match the enabled Sonnet model; that is unverified.

### Develop a spec

This optional path uses the core Matt Pocock workflow, not every skill in that collection. Command discovery and supporting-file loading were tested. The end-to-end project setup, tracker publication and implementation path is untested.

1. Run `/skill:setup-matt-pocock-skills` once for the project. Use its configured tracker. If none is usable inside the sandbox, choose the local Markdown option.
2. Run `/skill:grill-with-docs <idea>` to settle requirements and domain terms. Use `grill-me` instead when you want a stateless interview.
3. Run `/skill:to-spec` after the discussion. It synthesizes the existing context rather than starting another interview.
4. Run `/skill:to-tickets` against the spec. Review and approve the proposed slices and blocking relationships before publication.
5. Run `/skill:implement <ticket reference>` for one ticket, or `/skill:implement-spec <spec reference>` to orchestrate the graph. Pass the spec and ticket references when starting a fresh session.
6. Use `/skill:code-review <fixed point>` when requesting a two-axis standards/spec review directly. The implementation playbooks also include code review.

Keep implementation worktrees inside the selected project and run subagents in the existing sandbox. Do not start another `omp-workspace` launcher from a linked worktree. External tracker access still needs credentials available within the allowed boundary. Never mount the host credential store to make it work.

Invoking a playbook does not authorize its commit, push, publication or external-tracker steps. Those actions remain subject to the explicit-request rule above. `oss-publish` prepares a release; merely loading it does not authorize one. Roll back project edits through the human-reviewed Git and backup process at the end of this guide.

## Commit and sign

Commits made in the sandbox are unsigned, and the sandbox cannot push. Sign and push from the host after the session ends. The rules ask the agent to commit only when you request it.

```mermaid
flowchart TD
    A[Agent commits in the sandbox, unsigned] --> B[You close the workspace session]
    B --> C{git check-signed}
    C -- all signed --> G[git push]
    C -- unsigned commits --> D[git sign-unpushed]
    D -- signing fails --> E["Branch unchanged: fix the key or agent and retry"]
    D -- signed --> G
    G --> H{pre-push hook}
    H -- unsigned commit found --> I[Push refused]
    H -- all signed --> J[Repository pre-push hook, then the remote]
```

### What the sandbox lacks

A test in the sandbox with a throwaway project showed these limits:

- Git is `/usr/bin/git`, but there is no global Git config. `git commit` fails with "Author identity unknown" until an identity is supplied.
- There is no GnuPG key or agent socket in the sandbox, so commits are unsigned.
- SSH remotes fail host-key verification, and HTTPS pushes find no credentials. The shared network still allows public fetches.

Ask the agent to pass the identity per command, for example `git -c user.name=... -c user.email=... commit`. That keeps a placeholder out of the project's `.git/config`, so the host later signs with your own identity.

### Sign and push on the host

1. Close the workspace session, so the agent cannot change the history while you rewrite it.
2. In the project, list the commits that lack a valid signature:

   ```bash
   git check-signed
   ```

3. Preview what the next step rewrites:

   ```bash
   git sign-unpushed --dry-run
   ```

4. Sign them. Add `--reset-author` when the sandbox used a placeholder author:

   ```bash
   git sign-unpushed
   ```

5. Push. The pre-push hook checks the signatures once more:

   ```bash
   git push
   ```

Both commands check `@{upstream}..HEAD`, or every commit that no remote-tracking branch contains when the branch has no upstream. Pass a `<base>` to `git sign-unpushed` to use `<base>..HEAD` instead. Run `git-check-signed --help` or `git-sign-unpushed --help` for usage; `git <subcommand> --help` looks for a man page that does not exist.

`git sign-unpushed` rebases from the oldest unsigned commit. Earlier commits keep their hashes. Every commit from that point on gets a new hash, and you become the committer. Authors stay unchanged unless you pass `--reset-author`, which applies to every rewritten commit. The command prints the previous tip with the `git reset --hard` command that restores it.

### Run the signing commands from lazygit

Lazygit can run `git check-signed` and `git sign-unpushed` from its Commits tab. The [lazygit configuration](https://github.com/ppalazon/dotfiles/blob/HEAD/editors/.config/lazygit/config.yml) defines two custom commands:

| Key | Action |
| --- | --- |
| `x` | Runs `git check-signed` and shows its output in a popup: the unsigned unpushed commits, the all-signed message, or the refusal for a repository config that can run programs. |
| `X` | Opens a menu with `git sign-unpushed --dry-run`, `git sign-unpushed` and `git sign-unpushed --reset-author`. |

The `X` custom command runs in the terminal. Lazygit suspends itself, so the GnuPG passphrase prompt can appear. By default it then waits for Enter, so the terminal output, including the previous tip, stays visible. The `--dry-run` entry rewrites nothing and prints no tip.

Follow [Sign and push on the host](#sign-and-push-on-the-host) and the [Safeguards](#safeguards) unchanged. Keep `~/bin/sh` on the PATH that lazygit inherits, because Git finds the subcommands there.

A test ran lazygit 0.68.0 in a pseudo-terminal against a repository with two unsigned unpushed commits and one pushed commit. It used a throwaway GnuPG key with a passphrase and `pinentry-tty`. The `x` custom command listed the two unsigned commits. The `--dry-run` entry changed nothing, and the `git sign-unpushed` entry rewrote both commits with valid signatures. The pushed commit kept its hash, and `git check-signed` then exited 0. The `--reset-author` entry, a graphical pinentry and your real key are untested.

### Safeguards

The agent can write the project's `.git/config`, and Git runs some configured programs on the host. Both commands therefore refuse to run when the repository-local config sets any of these keys: `core.fsmonitor`, `gpg.program` and the format-specific `gpg.*.program`, `filter.*`, `diff.*.command`, `diff.*.textconv`, `merge.*.driver`, `include.path` and `includeIf.*`. Inspect the config with `git config --local --list`. Set `GIT_SIGNING_TRUST_LOCAL_CONFIG=1` only for a repository you trust.

`git sign-unpushed` also disables hooks for the rebase and each amend. It refuses a dirty tracked tree, a detached HEAD, a merge or rebase in progress, and merge commits in the range it would rewrite. If signing fails, it aborts the rebase and leaves the branch where it was.

### The pre-push hook

`core.hooksPath` points Git at `~/.config/git/hooks` for every repository. The `pre-push` hook there checks the commits each pushed ref adds. It accepts signature status `G` (good) and `U` (valid, key not marked trusted). Anything else blocks the push and names the commit. Branch deletions pass. When the check succeeds, the hook runs the repository's own `pre-push` hook.

A global hooks path hides each repository's `.git/hooks`. The other client-side hook names in that directory are symlinks to `chain-hooks`, which runs the repository's hook of the same name. This keeps hooks such as the pre-commit gitleaks hook in this repository working.

The gate is a check on your own mistakes, not an enforcement boundary:

- `git push --no-verify` skips it.
- A repository-local `core.hooksPath`, which the agent can set, overrides the global one.
- It verifies against your host keyring. GitHub's "Verified" badge also needs the public key uploaded and a matching committer email. Enable "Require signed commits" on the branch for server-side enforcement.
- `pre-commit install` may refuse while `core.hooksPath` is set. This is an expectation, not a tested result. Hooks that are already installed keep running through the chain.

### Troubleshoot signing

**Symptom**: `this repository's config can run programs (keys above)`

**Cause**: the local config sets one of the guarded keys.

**Fix**: run `git config --local --list`, remove the key, or set `GIT_SIGNING_TRUST_LOCAL_CONFIG=1` for a trusted repository.

**Symptom**: `signing failed; the branch is unchanged`

**Cause**: GnuPG could not sign, for example because the key is missing or pinentry has no terminal.

**Fix**: run `gpg --list-secret-keys`, then sign a test string with `echo test | gpg --clearsign`. The command sets `GPG_TTY` when it runs in a terminal.

**Symptom**: `merge commits in the range to rewrite would be flattened`

**Cause**: a rebase would drop merge commits.

**Fix**: sign those commits by hand or rewrite the branch as linear history first.

**Symptom**: `git-check-signed not found`

**Cause**: the scripts package is not stowed, so neither the PATH nor `~/bin/sh/git-check-signed` has the command.

**Fix**: run `./scripts/bin/sh/dotfiles-stow`.

Signing with your real key, including the pinentry prompt, is untested here. The scripts and hooks are covered by a test with a throwaway key.

## Show agent state in Herdr

Start `omp-workspace` in a [Herdr](https://herdr.dev/tui/) pane, and the launcher reports the session to Herdr as `omp-workspace` with the state idle, working or blocked. No setup is needed beyond the [host setup](#set-up-the-host). Outside Herdr, and in `omp-workspace shell`, the launcher reports nothing and starts the sandbox as before. The relay tests cover the launcher side. The display in Herdr is untested (see [Check the state in a live pane](#check-the-state-in-a-live-pane)).

Herdr stays on the host. The sandbox gets no Herdr socket and no `HERDR_*` variables. It gets one write-only pipe, and the launcher relays the reports that arrive on it.

```mermaid
sequenceDiagram
    participant W as Isolated OMP
    participant L as Launcher on the host
    participant H as Herdr
    W->>L: State report on the one-way pipe
    alt Report names idle, working or blocked
        L->>H: Report the state of this pane
    else Report is malformed or names another state
        L->>L: Drop the report
    end
    Note over L,H: A failing or slow Herdr call is ignored
    W-->>L: Session ends
    L->>H: Release the pane
```

### Relay activation and reported states

The launcher turns the relay on when `HERDR_ENV` is `1`, `HERDR_PANE_ID` is a plain pane id such as `w1:p2`, and `HERDR_BIN_PATH` is an absolute path to an executable file. When all three hold, the launcher does the following:

- It adds the [`herdr-state.ts`](https://github.com/ppalazon/dotfiles/blob/HEAD/tui/.config/omp-workspace/extensions/herdr-state.ts) extension to the OMP command line with an explicit `-e`. `--no-extensions` stays on, so OMP loads nothing else.
- It opens a pipe, gives the sandbox the write end as file descriptor 3 and sets `OMP_WORKSPACE_HERDR_FD=3`. It still closes every other descriptor above stderr.
- It stays running as the parent of the sandbox instead of replacing itself with it. It ignores SIGINT, SIGQUIT and SIGTSTP, forwards SIGTERM and SIGHUP to the sandbox, and returns the sandbox's exit status.

The extension reports for the main agent only. Subagents never report.

| OMP event | Reported state |
| --- | --- |
| Session start | `idle` |
| Agent start, turn start | `working` |
| Agent end | `idle`, after a 250 ms delay that a new turn cancels |
| `ask` tool call, tool approval request | `blocked` until the call returns or the approval resolves |

The launcher checks every line before it calls Herdr. It accepts a JSON object whose `state` is `idle`, `working` or `blocked`. An optional `message` must be a string. The launcher replaces non-printing characters in the message and cuts it to 120 characters. It drops lines over 1,024 bytes and everything else that fails these checks. When several reports arrive together, it sends only the newest.

Each call carries the fixed source and agent name `omp-workspace` and the pane id from the host environment. When the sandbox exits, the launcher releases the pane.

### Check the state in a live pane

The [relay tests](#verify-and-recover-project-work) use a fake `herdr`. The steps below have not run in a live Herdr pane, and no test has loaded the extension in OMP.

1. In a Herdr pane, start the workspace:

   ```bash
   cd <project>
   omp-workspace
   ```

2. From another Herdr pane, list the agents:

   ```bash
   herdr agent list
   ```

   Expect an agent named `omp-workspace` in the state idle.
3. Send a prompt in the workspace. Expect `working` in the list while OMP works, and `idle` after the turn ends. Expect `blocked` while an `ask` question waits for you.
4. Quit OMP. Expect the agent to leave the list.

### Limits

The statements about Herdr below follow its guide [Add Herdr support to your agent](https://herdr.dev/tui/docs/add-herdr-support/) for Herdr 0.9.5.

- The launcher reports no resume command, because Herdr would run it in the pane on the host, outside the sandbox. Herdr therefore does not restore the session after a Herdr server restart.
- The sandboxed agent controls the state and message of its own pane. It cannot address another pane or change the agent name.
- A launcher stopped with SIGKILL cannot release the pane. Herdr clears the entry when the pane returns to an idle shell prompt, usually within seconds.
- Herdr failures never reach the workspace. Each Herdr call has a 2 second timeout, and the launcher ignores its errors. A broken Herdr shows as a missing agent.
- The native Herdr OMP integration (`herdr integration install omp`) does not apply here. The sandbox loads no discovered extensions and cannot see `~/.omp`.
- Completion alerts depend on Herdr acting on the reported state. Inside the sandbox, `PI_NO_DESKTOP_NOTIFY=1` is set, and the `PI_CONFIG_FILES` setting that [`herdr-notifications.sh`](https://github.com/ppalazon/dotfiles/blob/HEAD/base/.bash.d/herdr-notifications.sh) exports in host shells inside a Herdr pane is not passed in. Whether Herdr alerts for this source is untested.

### Troubleshoot Herdr state

**Symptom**: `herdr agent list` shows no `omp-workspace` agent for a running session.

**Cause**: the relay is off, or no report reaches the launcher. The relay is off for `omp-workspace shell`, for a launch outside a Herdr pane, for an invalid `HERDR_PANE_ID` and for an unusable `HERDR_BIN_PATH`. A failure to load the extension is an untested cause.

**Fix**: in the pane where you started the workspace, run the commands below before you launch again. Expect `1`, a pane id and an absolute path, then `executable`.

```bash
printf '%s\n' "$HERDR_ENV" "$HERDR_PANE_ID" "$HERDR_BIN_PATH"
test -x "$HERDR_BIN_PATH" && echo executable
```

**Symptom**: The `omp-workspace` agent stays in the list after OMP exited.

**Cause**: the launcher ended before it could release the pane, for example after SIGKILL.

**Fix**: wait a few seconds. Herdr clears the entry when the pane returns to a shell prompt. This recovery is untested.

## Credential handoff

The two [user units](https://github.com/ppalazon/dotfiles/tree/HEAD/systemd/.config/systemd/user/) keep the provider vault and broker bearer on the host. A workspace receives only the scoped client bearer in its environment.

```mermaid
sequenceDiagram
    participant W as Isolated OMP
    participant G as Host gateway :14000
    participant B as Host broker :18765
    participant P as Model provider
    G->>B: Authenticate with host broker bearer
    B-->>G: Credential snapshot, refresh tokens withheld
    W->>G: Request with scoped client bearer
    alt Authorized model and available credentials
        G->>P: Provider request with host credentials
        P-->>G: Model response
        G-->>W: Response, no provider credentials
    else Model denied or gateway unavailable
        G--xW: Fail, no local-credential fallback
    end
```

The scoped client grant admits only the models in [Choose a model](#choose-a-model). The host gateway supplies provider credentials; the workspace uses its scoped bearer for both providers.

The bearer cannot call gateway `/v1/usage` or `/v1/credentials/check`, or request a model outside its grant. It can spend either authorized model's quota and is readable by workspace processes. Keep `client.token` private; never paste it into prompts or logs. See the [OMP broker/gateway contract](https://github.com/can1357/oh-my-pi/blob/main/docs/auth-broker-gateway.md).

## Protected and unprotected access

Bubblewrap mounts the selected project read/write at its canonical absolute path. It exposes `/usr` read-only, synthetic `/dev`, isolated `/proc`, fresh `/tmp` and `/run`, minimal account files, resolved DNS/TLS runtime files, curated configuration and this workspace's state-home.

The host home, OMP credential store, SSH keys, other projects, host process table and inherited descriptors above stderr are absent. The one exception is the write-only report pipe that [Show agent state in Herdr](#show-agent-state-in-herdr) describes, and it exists only in a Herdr pane. The launcher builds a fresh environment without host API keys, proxies, SSH agents, display or D-Bus variables. The dotfiles repository's private subtree is masked empty and read-only when the repository itself is selected.

Internet access deliberately shares the host network namespace. Host and LAN services remain reachable; network exfiltration is possible. Filesystem isolation cannot prevent network-mediated access to a service that exposes host files or actions.

Share trusted project trees only. Project `.env` files and Git history are model-readable. Hardlinks to private files and host control sockets already inside a project remain shared capabilities. Use a sanitized checkout for secret-bearing projects.

Namespaces do not protect against kernel vulnerabilities, resource exhaustion or malicious terminal output. Stdin/stdout/stderr remain connected for interaction. OMP flags cannot add host mounts, but explicit flags can change assistant behavior within the mounted boundary.

The launcher rejects broad or sensitive selections, external Git metadata and linked worktrees. It has no unsandboxed fallback. Selecting a project through a symlink shares its canonical path and state; moving the project to another path selects different state.

## Configuration and persistent state

| Where (repository → host) | What | Why | Breaks if |
| --- | --- | --- | --- |
| `scripts/bin/py/omp-workspace` → `~/bin/py/omp-workspace` | Setup, path guards, the common shell/OMP sandbox builder and the Herdr state relay. | The whole assistant and its children share one OS boundary. | Running plain `omp` bypasses isolation; missing Bubblewrap or namespaces stops launch. |
| `tui/.config/omp-workspace/` → `~/.config/omp-workspace/` | Read-only config overlay, native provider overrides, rules, agents, commands and the curated skill catalog. | Stow's real target is mounted at `/opt/omp-workspace`, avoiding dangling host symlinks. | Missing curated files, including `agents/` and `extensions/`, prevent launch; an extra OMP overlay can override behavior. |
| `tui/.config/omp-workspace/extensions/herdr-state.ts` → `~/.config/omp-workspace/extensions/herdr-state.ts` | Extension that writes the main agent's state to the report pipe. The launcher loads it with `-e` only in a Herdr pane. | Herdr sees the state without a socket in the sandbox. | A missing file inside an existing `extensions/` directory is untested. |
| `systemd/.config/systemd/user/omp-workspace-{broker,gateway}.service` → `~/.config/systemd/user/` | Default-profile host services on dedicated loopback ports. | Provider credentials stay outside workspace mounts. | Login failure, occupied ports or inactive units prevent model requests. |
| Launcher-generated `~/.local/state/omp-workspace-gateway/` (not in Git) | Mode-0700 directory; mode-0600 `client.token` and `clients.json`. | The digest grant can change without token rotation. | Symlinked components, malformed tokens or unrelated grants cause setup to refuse. |
| Launcher-generated `~/.local/state/omp-workspaces/<sha256-of-canonical-path>/home` (not in Git) | Per-project state mounted at `/home/omp`, including `.omp`, sessions, caches and extracted native addons. | State persists without mounting the host OMP store or another workspace. | Deleting it loses sessions and caches; changing the project path selects another state-home. |
| `scripts/bin/sh/git-check-signed`, `scripts/bin/sh/git-sign-unpushed` → `~/bin/sh/` | The `git check-signed` and `git sign-unpushed` host subcommands. | Verify and add signatures that the sandbox cannot make. | Without `~/bin/sh` on PATH, Git cannot find the subcommands; the hook falls back to `~/bin/sh/git-check-signed`. |
| `editors/.config/git/hooks/` → `~/.config/git/hooks/` | The `pre-push` signature gate, the `chain-hooks` shim and symlinks to it for nine other hook names. | A global hooks path hides repository hooks, and the shim runs them again. | Removing `chain-hooks` stops repository hooks such as pre-commit; a repository-local `core.hooksPath` bypasses the gate. |
| `editors/.config/git/config` → `~/.config/git/config` | Sets `core.hooksPath = ~/.config/git/hooks`. | Applies the gate to every repository on the host. | Removing the line disables the gate and the shim for all repositories. |
| `editors/.config/lazygit/config.yml` → `~/.config/lazygit/config.yml` | Custom commands `x` and `X` in the Commits tab, plus the `delta` diff renderer. | Run the signing commands without leaving lazygit. | Without `~/bin/sh` on lazygit's PATH, Git cannot find the subcommands. |

Runtime settings writes affect the dedicated `.omp/agent/config.yml`; the explicit curated overlay stays authoritative unless the operator supplies another overlay or runtime flag. Browser/computer integration, shared LSP, project skill/MCP loading, memory, autolearn and auto-updates are disabled. System or project-local toolchains remain available; home-based toolchains do not.

The workspace disables OMP's first-run setup wizard because host setup supplies the model gateway. Interactive sessions retain the `ask` tool; headless launches omit it because OMP requires a form UI.

To change a default or helper model, edit its `modelRoles` selector in [config.yml](https://github.com/ppalazon/dotfiles/blob/HEAD/tui/.config/omp-workspace/config.yml). The selected model must also be enabled and granted.

To add or remove a selectable model, keep `enabledModels` in that file and `MODEL_IDS` in the [launcher](https://github.com/ppalazon/dotfiles/blob/HEAD/scripts/bin/py/omp-workspace) aligned. Maintain a gateway override for each allowed provider in [models.yml](https://github.com/ppalazon/dotfiles/blob/HEAD/tui/.config/omp-workspace/models.yml), and update any role that names a removed model.

Rerun `omp-workspace setup` on the host to update the grant without rotating its token. Gateway client limits reload within ten seconds. Every configured model must be advertised before setup or normal startup succeeds. There is no automatic provider fallback.

### Skill provenance

Skills are snapshots copied into [the curated skills directory](https://github.com/ppalazon/dotfiles/tree/HEAD/tui/.config/omp-workspace/skills/), including referenced support files. Most come from `$HOME/.agents/skills`; the technical-writer collection comes from its upstream repository. The host skills directory is not mounted. The recorded folder hashes below identify installed snapshots, not upstream release commits. No folder hash is recorded for the other vendored skills.

| Skill | Installed folder hash | Included files |
| --- | --- | --- |
| `diagnosing-bugs` | `5fdd6cc53385395441910b026c72d71768e993d4` | `SKILL.md`, `scripts/hitl-loop.template.sh` |
| `tdd` | `667dbdd00c09d0e2189e082986e6a4d61a67c2a6` | `SKILL.md`, `tests.md`, `mocking.md` |
| `codebase-design` | `4cbe1c131e1ea54109cb1e4e5f3c505810db6606` | `SKILL.md`, `DEEPENING.md`, `DESIGN-IT-TWICE.md` |
| `frontend-design` | `d79e2a5bb4df4a386c2adcdd9ab8709bba28c3f6` | `SKILL.md`, Apache-2.0 `LICENSE.txt` |

The Matt Pocock-derived playbooks use [mattpocock/skills](https://github.com/mattpocock/skills), whose [MIT license](https://raw.githubusercontent.com/mattpocock/skills/main/LICENSE) is included as `MATT-POCOCK-LICENSE`. The frontend and humanizer skills include their own license files. `oss-publish` is copied from the installed skills; an upstream revision is not recorded for it.

The technical-writer collection is copied from [riekelt/technical-writer](https://github.com/riekelt/technical-writer) version 1.9.0, commit `d6c17be81adad54ee9b0fc90af54e3817846011d`, under its MIT license, saved as `RIEKELT-TECHNICAL-WRITER-LICENSE`. It supplies the eleven writing skills, the `agents/` and the two documentation commands.

Updates are explicit repository edits, never startup downloads. Keep `skills.includeSkills` and the vendored directories aligned, then rerun the repository's Stow script. Tool-specific `agents/openai.yaml` and unrelated skills are omitted.

## Recover a failed launch

### Gateway does not advertise the selected model

The error names the missing models and their provider login commands. These interactive host-login branches are untested. Run only the command for the provider named in the error:

| Missing provider | Host login command |
| --- | --- |
| Anthropic | `/usr/bin/omp login anthropic` |
| OpenAI Codex | `/usr/bin/omp login openai-codex` |

After login, rerun `omp-workspace setup` on the host. Never solve a missing login by mounting `agent.db` or forwarding provider credentials.

### Gateway unavailable or client rejected

Inspect only the owned services:

```bash
systemctl --user status omp-workspace-broker omp-workspace-gateway
journalctl --user -u omp-workspace-broker -u omp-workspace-gateway -n 50
```

Restart the gateway after diagnosing its failure:

```bash
systemctl --user start omp-workspace-gateway.service
omp-workspace setup
```

If a dedicated port is occupied by another listener, resolve the conflict manually. The launcher never kills that listener or rotates a token implicitly. Port-conflict recovery is an untested manual branch.

Stop both owned units when finished with all workspaces:

```bash
systemctl --user stop omp-workspace-gateway.service omp-workspace-broker.service
```

Stopping services preserves their state; the next normal launch starts them again. A gateway outage must fail model calls instead of using local credentials.

### External Git metadata or blocked dependencies

Use a self-contained clone for linked worktrees or repositories whose Git/common directory lives outside the selected directory. Launch from the project root rather than a nested directory whose Git metadata sits above it.

Use project-local or system dependencies when an external symlink or home toolchain is unavailable. Do not mount more of the home directory to make a command work. This dependency-replacement branch is untested because each project has its own toolchain.

### Namespace failure or missing configuration

A namespace failure is fatal. Repair host user-namespace/Bubblewrap support, then rerun the boundary tests below. Never substitute plain `omp` as a protected fallback. Host namespace recovery is an untested manual branch; the failure behavior is covered by the tests.

For missing configuration, rerun the repository's Stow script. Inspect conflicting generated state files manually; setup refuses symlinked state and unrelated grants rather than overwriting them.

## Verify and recover project work

Run the actual boundary tests after upgrading OMP or Bubblewrap:

```bash
cd ~/dotfiles
bash tests/omp-workspace.sh
```

The tests use disposable sentinels. They cover positive project work, failed external reads through shell/Python/OMP, environment/descriptor isolation, process isolation, read-only mounts, persistence, path guards, private masking and fatal sandbox failures.

Run the signing tests with the same discipline:

```bash
bash tests/git-signing.sh
```

They use a throwaway GnuPG key and local bare remotes. They cover listing and signing unpushed commits while pushed hashes, authors, subjects and trees stay unchanged, the refusals, a failed signing restoring the branch, a repository-local `gpg.program` that never runs, the pre-push gate, and the pass-through to a repository's own hooks.

Run the Herdr relay tests from the same directory. They need no Bubblewrap:

```bash
bash tests/omp-workspace-reporter.sh
```

They replace `herdr` with a logging script and the sandbox with a plain child process. They cover the pane and agent name on every call, report order and the absence of a resume command. They also cover dropped and cleaned input, the release on exit, preserved exit codes, descriptor and signal handling, and the checks that turn the relay on. They do not load the extension in OMP or pass the pipe through Bubblewrap.

Inspect a project's deterministic troubleshooting shell without starting the gateway or needing login:

```bash
cd <project>
omp-workspace shell
```

A successful task still needs its own observable acceptance check. `/verify` reports relevant checks; it does not prove every security property or restore files.

Review Git changes yourself before committing. Restore tracked changes only after reviewing the diff, and keep backups for valuable data. Sessions, `/new` and `/handoff` do not restore untracked or deleted project files. After a rewrite, `git sign-unpushed` prints the previous tip for `git reset --hard`. To roll back the workflow installation, stop the owned services and restore the repository files through a human-reviewed Git change, then rerun Stow; saved state remains until you explicitly remove it.

For native behavior, consult OMP's [configuration discovery](https://github.com/can1357/oh-my-pi/blob/main/docs/config-usage.md), [model configuration](https://github.com/can1357/oh-my-pi/blob/main/docs/models.md), [skills](https://github.com/can1357/oh-my-pi/blob/main/docs/skills.md), [slash commands](https://github.com/can1357/oh-my-pi/blob/main/docs/slash-command-internals.md), [keybindings](https://github.com/can1357/oh-my-pi/blob/main/docs/keybindings.md) and [approval limitations](https://github.com/can1357/oh-my-pi/blob/main/docs/approval-mode.md).
