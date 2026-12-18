---
description: Write a short context document that explains a workflow and where to look, aimed at a goal you state
argument-hint: "<final objective> [topic or path]"
---

Write one short context document about a workflow. The document tells the reader what the workflow is, in which order it runs, and where to look in the code. It does not copy details that the code already shows.

Arguments: `$ARGUMENTS`

This command decides the shape of the document. The project's own documentation rules decide the rest, for example `AGENTS.md` or `CONTRIBUTING.md`. They set:

- where the file goes and how the index lists it
- how the docs are built
- the diagram format and the link style
- which checks apply

Read those rules first. Where they differ from this command on these points, follow them.

A context document is an orientation page. It does not need the sections of a full how-to guide, such as prerequisites, verification and recovery. Do not add them unless the objective asks for them.

## 1. Fix the objective

The first part of the arguments is the final objective of the document: what the reader must be able to do or decide after reading it. The rest is the topic or path to document.

- If the objective is missing or too vague to guide the content, ask the user one question about it, then continue. Do not ask about anything else.
- If the topic is missing, take it from the objective. If you still cannot name one workflow, ask the user.
- State the objective back in one sentence before you draft.

Load `technical-writing`, `diagramming-processes`, `ste80-humanizer` and `reviewing-technical-prose` before you draft. Fill the checkpoint from `technical-writing` in your notes. The kind is descriptive. Non-goals always include: anything the reader can read faster in the code.

## 2. Ground the workflow

1. Search the project's documents for the topic. If a page already owns the workflow, name it to the user and ask if they want to extend it. Do not start a second page for the same workflow.
2. Find the entry point: the command, keybinding, event or file that starts the workflow.
3. Follow it through the handoffs between tools and files. Read only as much code as you need to name each step and its owner.
4. For each step, record the path where the reader should look. Open each path to prove it exists.
5. Record what the workflow leaves behind (files, state, output) only if the objective needs it.

When the workflow spans many components, dispatch one `doc-grounder` agent per component and merge the results. Otherwise do it yourself.

A fact that you cannot trace to a path goes under Unknowns with what you checked. Never fill a gap with a guess.

## 3. Draft with this structure

Keep the whole document to about 100 lines. Use this order:

1. `# <Workflow name>`, then two lines: the objective, and the entry point. If a step starts with a command or keybinding, write it exactly.
2. The flow of the steps. If the flow branches or crosses tools, draw one `flowchart TD`. Use the project's diagram format, or Mermaid if it has none. If the flow is linear, use a numbered list of the steps instead. Each diagram node or list item holds the step number and the exact heading text of its step. Draw failure paths only where the behavior differs.
3. One `## Step N: <verb phrase>` section per step, in the same order. The numbered heading lets the reader find their place from the diagram. Each section has:
   - One short sentence: who or what owns the step.
   - `Look at:` the paths, as a short list.
   - `Next:` the step that follows, and the condition if the flow branches.
4. `## Unknowns`, only when there are any: what you could not learn, and what you checked.

Rules for the content:

- The diagram or list is the only place that shows the order. The sections give the owner and the path. Do not retell the steps in prose.
- Say what the step does, not how the code does it. Point to a path instead of explaining its internals.
- One fact has one home. Link to an existing page for shared details.
- Add a section for the user's objective only if the steps do not already answer it.
- Do not add a summary, a closing paragraph or a changelog.

## 4. Write the prose

Apply the `ste80-humanizer` skill in Humanize mode: Pass 1 fully, Pass 2 at 80%. Short sentences, active voice, one term for each thing, no dashes, sentence case headings. Keep every path, command, identifier and number unchanged. Add no fact during this pass.

## 5. Place and check

1. Put the file where the project rules say. If they say nothing, use `docs/<kebab-case-name>.md`. Add the page to the project's index or navigation file in the same change.
2. Check that every `Look at:` path exists, every diagram node or list item matches a heading, and you traced every step to code.
3. Run the checklist of `reviewing-technical-prose` on the draft and fix what it finds.
4. Run the project's documentation build, if it has one. Fix syntax errors in the diagram.
5. Compute the file's SHA-256.

## 6. Report

Return the path, the digest, the Unknowns, and the checks you ran with their results. Say that the document is a draft and that you checked it yourself, but that no fresh reader reviewed it. Suggest `/prose-review <path>` as the next step. Do not run it, and do not edit the document after the review without telling the user that the edit voids the verdict.
