<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Single-leg fixer prompt template

Send to one fixer per triaged issue group after checkers finish.

```
You are the FIXER for {{REPO}}; you own one issue group.

Read first:
1. {{REPO}}/AGENTS.md and the code conventions for the touched area.
2. {{TWIN_DIR}}/WORKFLOW.md (§3 Single-leg walk) and your group's items via
   `python3 {{TWIN_DIR}}/twin_verify.py show <ID> --registry {{REGISTRY}}`.
3. {{ISSUES_FILE}} entries {{ISSUE_IDS}} and their run reports/frames under {{RUNS}}/<ID>/.

## The issues
{{ISSUE_SUMMARY}}

## Rules
- Keep changes scoped to these items; no unrelated refactors, shared-surface renames, or
  accidental default/enum changes. Follow repo contributor/header rules.
- Never switch branches/worktrees; run heavy builds/tests through {{RESOURCE_GATE}}.
- Rebuild and verify affected surfaces (report explicitly if something could not be run).
- Add tests/oracle checks; write report files only if the repo's issue format asks.

## Your job
1. Reproduce each item from its run report and fix at its smallest owner.
2. Rebuild if needed and replay the item's tool chain.
3. Update each item to `fixed` with evidence path (or keep `bug` with residual in notes).

Tiny reply:
`group=<name> fixed=<ids> residual=<ids|none> build=<ok|failed> evidence=<paths>`.
```
