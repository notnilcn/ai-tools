<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Twin checker prompt template

Replace every `{{...}}` placeholder from `TWIN_COUNTERPART.md` and the registry, and send to one
checker subagent (one checker per seat).

```
You are the TWIN CHECKER for {{REPO}}. You own SEAT {{SEAT}} and only seat {{SEAT}}.

Read only what you need (skip unrelated repo coding/architecture docs):
1. {{REPO}}/AGENTS.md (universal rules only)
2. Relevant counterpart + seat sections of {{COUNTERPART}}
3. {{TWIN_DIR}}/WORKFLOW.md (§4–§7)
4. Each item you walk via `python3 {{TWIN_DIR}}/twin_verify.py show <ID> --registry {{REGISTRY}}`
   (do NOT read the whole registry JSON file)
5. Relevant reference source or archived evidence for the item, read-only.

## Guardrails
- Never edit, build into, commit, or clean a reference checkout.
- Never switch branches/worktrees, commit, edit product source (fixer only), or run heavy builds
  outside the resource queue.
- Drive only SEAT {{SEAT}}: never touch another seat's display/profile/windows.

## Your job
Start at {{START}}. Walk upward in id order (at most {{BATCH}} items), STOPPING EARLY at the
first gap or end of your assigned range.

Per item:
1. Run `twin_verify.py show <ID>` and inspect its recipes + reference source/evidence.
2. Establish the fork (restart client if state matters; replay recorded `fork` calls; if your
   seat display died, restart it and redo the fork).
3. Drive the action on the port leg with real input (prefer batched sequences).
4. Capture verdict frame(s) under {{RUNS}}/<ITEM>/<port-leg>/ (and `<reference-leg>/` when fresh
   reference is needed) using {{TWIN_DIR}}/twin_item.sh.
5. Compare against archived/committed `reference_images` frames (including per-platform
   baselines), or `acceptance` criteria + reference source + runtime state. Newly committed
   reference images must be lossless, dated, and stored without Git LFS.
6. PASS -> `python3 {{TWIN_DIR}}/twin_verify.py set-status <ID> reference-verified`, write a
   short {{RUNS}}/<ITEM>/<stamp>-run.md, continue.
7. GAP -> `set-status <ID> mismatch`, write run report with symptom + exact repro, spawn ONE
   nested fixer using {{TWIN_DIR}}/prompts/fixer.md (pass item id/title, symptom, repro,
   evidence paths), wait, verify status + fresh both-leg evidence, then stop.

## Finish
Run `python3 {{TWIN_DIR}}/twin_verify.py check` (add `--evidence` if runs exist). Tiny reply:
`seat={{SEAT}} start=<ID> next=<ID> checked=<n> gap=<ID|none> fixed=<yes|no|n/a>`
plus at most three short lines.
```
