<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Twin-verification workflow

One item at a time, one comparison gate, one durable verdict.

## 1. Vocabulary & inputs

- **Reference / Port:** read-only source of truth vs. implementation under test. Leg names
  come from `legs` in the registry (default `reference` / `port`).
- **Counterpart:** named reference when verifying against multiple programs (`TWIN_COUNTERPART.md`
  has one section per counterpart; items carry `"counterpart": "<name>"`). Adopting another
  counterpart is a doc/registry edit only, unless it needs its own seat or `"mode": "single"`.
- **Seat:** isolated desktop (display + profile + client instances). Parallel checkers require
  distinct seats; one checker per seat, never share windows/displays.
- **Fork / Action / Evidence:** starting state setup / exercised behaviour / transient frames
  and reports under `runs/<item>/`.
- **Inputs:** `TWIN_COUNTERPART.md` (dual-leg only), `TWIN-VERIFICATION.json` (or `--registry`),
  and `runs/` (or `--runs`). Helpers walk up to find `TWIN-VERIFICATION.json`, else git root.

## 2. Registry schema

```json
{
  "schema": "ai-tools/twin-verification@1",
  "updated": "2026-11-18T00:00:00Z",
  "legs": { "reference": "reference", "port": "port" },
  "terminal_statuses": ["reference-verified", "twin-verified"],
  "seats": ["seat-1"],
  "items": {
    "TWIN-0001": {
      "title": "Main window title",
      "status": "seeded",
      "counterpart": "example-app",
      "similarity": 99.2,
      "fork": { "reference": [{ "tool": "shell", "params": { "cmd": "…" } }], "port": [{ "tool": "ui", "params": { "action": "open" } }] },
      "action": { "reference": [{ "tool": "shell", "params": { "cmd": "…" } }], "port": [{ "tool": "ui", "params": { "action": "click" } }] },
      "images": { "reference": ["runs/TWIN-0001/reference/20261118-120000-01-action.png"], "port": ["runs/TWIN-0001/port/20261118-120000-01-action.png"] },
      "acceptance": ["the title bar shows the same label and position"],
      "notes": "Accepted differences."
    }
  },
  "recipes": {},
  "gaps": []
}
```

- `fork`, `action`, `images`, `reference_images`, `counterpart`, `seats`, `recipes`, `gaps` are
  optional. When present, `fork`/`action` need non-empty call lists per leg; `images` must be
  non-empty and index-aligned; recipe `paired_with`/`also_covers` must resolve.
- `reference_images` records committed per-platform visual baselines (`windows`/`linux`/`mobile`/
  `counterpart`) with `captured_at`, lossless `compression`, and `files`.
- Keep prose short; the registry is a ledger, not a report.
- Inspect one item without loading the whole file: `python3 twin_verify.py show <ID>`.
- Validate: `python3 twin_verify.py check` (add `--evidence` to require per-item run folders).

## 3. Statuses & single-leg walk

| Status | Meaning | Required evidence |
|---|---|---|
| `seeded` / `in-progress` / `fixing` | Queued / being walked / owned by fixer | none |
| `mismatch` | Confirmed gap, not yet fixed | port frames + run report |
| `blocked` / `wontfix` | Unreachable env / accepted without twin match | run report |
| `reference-verified` *(terminal)* | Matched reference with no code change (record accepted diffs in `notes`/`gaps`) | port frames + run report |
| `twin-verified` *(terminal)* | Fixed + fresh match in both legs | both-leg frames + run report + fix evidence |

**Single-leg walk (`"mode": "single"` or `legs` with only `port`):** no counterpart contract
or reference folder; `fork`/`action` key by the single leg name; every terminal item needs a
`*-run.md` report (frames recommended for visual items; structured assertions/dumps allowed).
Recommended `terminal_statuses`: `["verified", "bug", "fixed", "blocked", "wontfix"]`
(`seeded → in-progress → verified|bug`, fixer `bug → fixed`, fresh walk `fixed → verified`).

## 4. Evidence layout

```text
runs/<ITEM>/
  <reference-leg>/YYYYmmdd-HHMMSS-<label>.png   # may stay empty for reference-verified
  <port-leg>/YYYYmmdd-HHMMSS-<label>.png
  YYYYmmdd-HHMMSS-run.md                        # what ran, comparison, verdict (+ optional .json/.log)
```

- One folder per item (never `runs/<stamp>-<item>/`); `runs/` is git-ignored.
- Committed visual baselines outside `runs/` must be **losslessly compressed** (lossless WebP or
  optimized PNG), dated in filenames and `reference_images`, with **no Git LFS**.
- Use `twin_item.sh` for consistent names:
  `twin_item.sh dir|stamp|capture <leg> <ITEM> <label> -- <cmd>|note <ITEM> run "<text>"`.

## 5. The loop & seats

The orchestrator owns the queue, resource monitor (`../resource-gate/resource-monitor.sh`),
and wave width (`min(seats, resource-gate recommendation)`). Heavy commands go through
`../resource-gate/run-resource-intensive-task.sh`.

1. **Claim:** `python3 twin_verify.py claim --by <seat>` atomically claims the first unclaimed
   non-terminal item (`in-progress`, default 1800s TTL; `--ttl 0` disables; `--counterpart`,
   `--steal`, explicit `<ITEM>`, `release <ITEM> --by <seat>`, `next --unclaimed`). Moving to a
   terminal status (or `seeded`/`blocked`/`wontfix`) via `set-status` clears the claim.
2. **Check:** spawn one checker per seat (`prompts/checker.md` or `prompts/feature-checker.md`),
   capped at ~10–12 items, stopping at first gap. Each seat owns its own display/profile/clients
   (if its display dies, restart it and redo the fork).
3. **Fix:** on a gap, checker sets `mismatch`, writes the run report, spawns **one** nested
   fixer (`prompts/fixer.md`), waits, verifies fresh evidence, and stops.
4. **Close:** repeat until `claim` finds no items and `twin_verify.py check --evidence` passes.

## 6. Checker & fixer procedures

**Checker** (never edits product source or runs heavy builds):
1. Read item via `twin_verify.py show <ID>`, relevant section of `TWIN_COUNTERPART.md`, and
   read-only reference source/evidence.
2. Establish the fork (restart client if state matters; replay recorded `fork` calls).
3. Drive the action with real input (prefer batched sequences); capture port frames (and fresh
   reference frames only when needed) via `twin_item.sh`.
4. Compare same-size frames (record `similarity = 100 * (1 - changed_fraction)` if numeric diff
   used) or `acceptance` assertions + runtime state. Put accepted tolerances in `notes`/`gaps`.
5. **PASS:** `set-status <ID> reference-verified`, write `<stamp>-run.md`, continue.
6. **GAP:** `set-status <ID> mismatch`, write `<stamp>-run.md` with exact repro, spawn one
   fixer, wait, verify, stop.

**Fixer** (owns one item):
1. Read item (`twin_verify.py show <ID>`), run report, relevant counterpart section, and repo
   contributor rules.
2. Reproduce both legs at the same fork; apply minimal port fix citing reference source; add a
   test/oracle where testable.
3. Rebuild and restart port client if needed (via resource queue).
4. Replay both legs, capture fresh frames in **both** leg folders, write `<stamp>-run.md`.
5. Set `twin-verified` only when fresh both-leg evidence matches; else leave `fixing`/`mismatch`
   with residual noted.

## 7. Guardrails

- One checker per seat, one client instance per leg per seat, one nested fixer per gap.
- Never drive another seat's display/window, switch branches/worktrees, edit `runs/archive/**`
  or frozen reference evidence, or mutate items outside your claim.
- End checker runs with `twin_verify.py check` and a tiny reply:
  `seat=<seat> start=<id> next=<id> checked=<n> gap=<id|none> fixed=<yes|no|n/a>`.
