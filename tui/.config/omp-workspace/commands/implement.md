---
description: Implement a ticket or spec with ponytail and tdd
argument-hint: <ticket reference or goal>
---
Read `skill://ponytail` and apply it (full level). Then read `skill://implement` and follow it for:

$ARGUMENTS

Overrides:
- Use `ponytail-review` alongside `code-review` for the final review.
- Invoking this command approves commits on the current branch. Do not push.
- When `$ARGUMENTS` names a ticket, keep its status current in the issue tracker, using the operations in `docs/agents/issue-tracker.md`:
  1. **Done**: after the work commits, tick each acceptance criterion the commits satisfy and leave the rest unticked. Comment the short commit hashes and the criteria still open.
  2. **Review**: after the review fixes are committed, comment the outcome of `code-review` and `ponytail-review`: findings fixed, findings left, and why.
  3. **Resolve**: close the ticket the tracker's way once every criterion is ticked and no review finding is left open. Otherwise the ticket stays open with the gap stated in the review comment.
