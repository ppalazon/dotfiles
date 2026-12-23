---
name: setup-mise
description: Mise, hk, and git-hook setup. Use when GLOSSARY.md or docs/adr/ has settled the stack, or the user asks for hooks, linting, or tasks, and the repo has no mise.toml.
---

# Setup mise

Declare the project's whole toolchain in one `mise.toml`, so a fresh clone is ready after `mise install`. When the project has secrets, also create a `.env` copied from `.env.example`. **Mise-first**: every tool, version, env var, and dev action lives in mise. Git hooks and project checks run through **hk** (https://hk.jdx.dev), which mise installs and which shares one set of steps across commits, the terminal, CI, and the agent. Reach outside mise only where mise has no way to express it, and record that gap in the report. The **host** is the user's own machine: tool installation runs there, never in the workspace.

The project is a git repository, empty or near-empty. The stack decisions live in `GLOSSARY.md` and `docs/adr/`, written by `/grill-with-docs`.

## Steps

1. **Read the stack.** Read `GLOSSARY.md`, `docs/adr/`, `AGENTS.md` / `CLAUDE.md`, and any manifest already present. Done when a list names each of: language(s), runtime, package manager, test runner, linter, formatter, build tool, extra services or CLIs (database client, `jq`, cloud CLI), and whether the project has secrets, each one named or `none`. Ask the user about each unknown, leading with your recommended answer.

2. **Resolve each tool against mise.** For every item from step 1, plus `hk` and `betterleaks` (the secret scanner of step 4), find its mise name with `mise registry <name>`, then pick a version with `mise latest <tool>`. Use `mise ls-remote <tool>` only when an ADR or the user pins a version series. Done when every item is **resolved** to a `tool@version`, **bundled** with a resolved tool, installed as a project dependency by the `setup` task, or marked a gap. An item is a gap when neither the registry nor a backend (`aqua:`, `npm:`, `cargo:`, `github:`) provides it.

3. **Write `mise.toml`.** Create the file by hand (`mise use` installs tools, which belongs to the host), with these entries in this order:
   - Top-level `min_version`, set to the version number (the first field) printed by `mise --version`.
   - `[tools]`: one `<tool> = "<version>"` entry per item resolved in step 2, with the exact version.
   - `[settings]`: settings the stack needs, found with `mise settings ls --all`.
   - `[env]`: project env vars, and `_.path` entries for project-local bin directories (hk finds project-installed linters there). A language environment uses its mise integration (Python: `_.python.venv = { path = ".venv", create = true }`). Secrets go in an untracked `.env` loaded through `_.file`; create a tracked `.env.example` listing each variable name without a value, then copy it to `.env` and tell the user to fill in the values (an empty `NAME=` overrides a value exported by the shell).
   - `[tasks.<name>]`: one task per dev action: `setup` (project dependencies, then `hk install --mise`), `dev`, `build`, `test`, `lint` (`hk check --all`), `fmt` (`hk fix --all`), and `check` (`depends` on `lint` and `test`). Every task has a `description`. Declare `sources` and `outputs` on tasks that read known input files and write known output files. Define only the tasks the stack uses.
   - mise `[hooks]`: `postinstall = { task = "setup" }`, so `mise install` also installs the project dependencies and the git hooks.

   Done when `min_version` is set; `[tools]` has an entry for every item marked resolved in step 2; mise `[hooks]` holds `postinstall`; every dev action of the stack from step 1 (install dependencies, run, build, test, lint, format) has a task of its own; and, when the project has secrets, `.env.example` and `.env` exist.

4. **Write `hk.pkl`.** Start from `amends "hk:/Config.pkl"` and `import "hk:/Builtins.pkl"`, then one top-level `steps` block: hk derives its `check`, `fix`, and `pre-commit` hooks from it (every other hook name must be declared in the hk `hooks` block). The block holds:
   - **Hygiene**, builtins that need no extra tool: `trailing_whitespace`, `newlines`, `mixed_line_ending`, `check_merge_conflict`, `check_case_conflict`, `check_added_large_files`, `check_symlinks`, `destroyed_symlinks`, `detect_private_key`, `check_executables_have_shebangs`, `check_shebang_scripts_are_executable`.
   - **Secret scan** `Builtins.betterleaks`: it scans the staged files at pre-commit and every file in `hk check --all`. When the project needs allowlist rules, add `config = ".betterleaks.toml"` to this step and to `betterleaks-commits` below (betterleaks loads no config on its own).
   - One entry per linter and formatter from step 1, picked from `hk builtins` or https://hk.jdx.dev/builtins. A linter with no builtin becomes a custom step with `glob`, `check`, and `fix`.

   Then an hk `hooks` block with a `pre-push` hook holding `["betterleaks-commits"] = (Builtins.betterleaks) { scan = "commits" }`, which scans every pushed commit, so a secret that one commit adds and a later commit removes still fails the push.

   Add these only when the spec or an ADR asks for them:
   - Conventional commits: `Builtins.check_conventional_commit` in a `commit-msg` hook.
   - Protected `main`/`master`: `["no-commit-to-branch"] = Builtins.no_commit_to_branch` in the `pre-commit` hook, not in the top-level `steps` (those also feed `check`, which CI runs on `main`). `/implement` commits on the current branch, so the spec must say a feature-branch workflow exists.
   - No submodules: `Builtins.forbid_submodules`.

   Done when every linter and formatter from step 1 has a step, the hygiene and secret-scan steps are present, the `pre-push` hook exists, and each tool is in `[tools]` or on `_.path`.

5. **Lock.** Run `mise lock`. Done when `mise.lock` lists every tool in `[tools]`.

6. **Configure the agent.** hk has no omp target, so use its generic output and omp's own MCP config.
   - Write `.omp/mcp.json`, which gives the agent hk's scoped, structured check and fix tools:
     ```json
     {
       "$schema": "https://raw.githubusercontent.com/can1357/oh-my-pi/main/packages/coding-agent/src/config/mcp-schema.json",
       "mcpServers": {
         "hk": { "type": "stdio", "command": "mise", "args": ["exec", "--", "hk", "mcp"] }
       }
     }
     ```
   - Add a `## Toolchain` section to `CLAUDE.md` when it exists, to `AGENTS.md` when only that exists, and ask which to create when neither does. The section holds what `mise.toml` and `hk.pkl` cannot say:
     - The rule "all commands go through `mise run <task>`".
     - The rule "run `mise run check` before finishing a change". omp has no hk stop-hook, so this line does that job.
     - Each gap from step 2 with its reason.
     - The output of `mise exec -- hk agent instructions --target generic`.

     Point to `mise.toml` for the tool and task lists.

   Done when `.omp/mcp.json` exists and the section holds every item above. When `mise which hk` fails, leave the generator output out and add its command to the report.

7. **Write `.gitignore` and `.gitattributes`.** Start from the `github/gitignore` template of each language and runtime from step 1 (https://github.com/github/gitignore), then add:
   - Secrets and local overrides: `.env`, `.env.*` with `!.env.example`, `mise.local.toml`, `hk.local.pkl`, `.config/hk.local.pkl`.
   - Every path created by `[env]` or by a task's `outputs` (virtualenvs, build output, dependency directories), and the caches and coverage output of each tool from step 1.
   - Editor, OS, and log noise: `.idea/`, `.vscode/`, `*.swp`, `.DS_Store`, `Thumbs.db`, `*.log`.

   Also write `.gitattributes` with `* text=auto eol=lf` and `binary` entries for the project's binary assets (`*.png`, `*.jpg`, `*.pdf`, fonts), so line endings stay stable for `mixed_line_ending`.

   Keep `mise.toml`, `mise.lock`, `hk.pkl`, `.gitattributes`, `.env.example`, and `.omp/mcp.json` tracked, plus `.betterleaks.toml` and `hk-baseline.json` when they exist. Done when `.gitattributes` exists, `git check-ignore` matches every ignored path above that exists in the project, and it matches none of the tracked files.

8. **Verify without installing.** Tool installation happens on the host, outside the workspace. Run `mise trust mise.toml`, then `mise tasks ls` and `mise doctor`. Run `mise which hk`; when it exits 0, also run `mise exec -- hk validate`. `mise exec` installs missing tools by default, so run it only after `mise which hk` succeeds. Done when `mise tasks ls` lists every task from step 3 and every `mise doctor` problem is a `tool ... is not installed` entry or the `mise is not activated` entry. `mise doctor` creates `.venv` when `[env]` declares a venv; step 7 ignores it.

## Optional generators

Offer each generator whose target the spec names. Done when each accepted generator's file exists.

- GitHub Actions workflow: `mise generate github-action --task check --write`
- Dev container: `mise generate devcontainer --write`

## Report

End with each gap outside mise with its reason, the generators accepted, and the host commands `mise install`, `mise exec -- hk validate` (when step 8 skipped it), then `mise run check`. Add `hk agent instructions --target generic` when step 6 left it out. Tell the user that `hk install --global --mise` (Git 2.54+) installs the hooks once per machine instead of per clone.
