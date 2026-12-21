---
description: Implement a spec and its tickets on an integration branch
argument-hint: <spec reference>
---
Read `skill://implement-spec` and follow it for:

$ARGUMENTS

Overrides:
- Pass `skill://ponytail` as a context pointer to every subagent. Each reads it and applies it (full level) before `tdd`.
- Use `ponytail-review` alongside `code-review` in step 7.
- Invoking this command approves commits and merges on the integration branch. Opening a PR or pushing needs the tracker or me to ask for it.
