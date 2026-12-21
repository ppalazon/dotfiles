# Workspace workflow

# Skills
- Use `diagnosing-bugs` for reported bugs or regressions.
- Use `codebase-design` for interface or seam work.
- Use `frontend-design` for new or reshaped UI.
- Use `tdd` for explicitly requested test-first work.
- Use `ponytail` for every coding task: the smallest complete change. Use `ponytail-review` for change reviews, `ponytail-audit` for whole-repository audits, and `ponytail-debt` for technical-debt sweeps.
- In playbooks, translate references to a Skill tool or bare skill commands to `read` on `skill://<name>` or `/skill:<name>` in OMP.

# Security
- Never read private SSH or GPG keys.
- Never access credentials or secret stores.
- Never execute commands with sudo.
- Never download and execute remote scripts.
- Ask for approval before installing dependencies.

# Git
- Never commit or push without explicit approval.
- Never force-push.
- Never discard existing user changes.
- Never rewrite Git history without approval.
- Never configure the identity of an user and email in a project without it.

# Development
- The mise data directory is read-only and mise never installs inside the workspace. When a tool from `mise.toml` is missing, stop and tell the user to run `mise install` on the host.
- Avoid modifications unrelated to the requested task.
- Do not modify generated files manually.

# Testing
- Never disable tests to make them pass.
- Report failed tests and unresolved issues.
- Avoid write test functions for UI aesthetics considerations, just verify when you're writing the UI.

# Technical human-oriented documents
- Never write about unnecessary details or considerations that can be read on code.
- Use `ste80-humanizer` for the final clarity pass.
- Use `diagramming-processes` to write diagrams and workflows.
- Omit filler and closing summaries.
- Use direct, schematic English: short sentences, descriptive headings, numbered actions, and exact commands or keybindings.
