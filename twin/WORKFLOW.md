<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Twin-verification workflow

A twin walk proves that one item of a port behaves like its reference. It is
deliberately small: one item at a time, one comparison gate, one durable status.

## 1. Vocabulary

| Term | Meaning |
|---|---|
| **Reference** | The read-only implementation the port must match (see the repository's `TWIN_COUNTERPART.md`). The reference leg is the source of truth. |
| **Port** | The implementation being verified. The port leg is what a run drives. |
| **Counterpart** | One named reference implementation, when a repository verifies its port against more than one. An item names the counterpart it is walked against; `TWIN_COUNTERPART.md` describes each one. A repository with a single reference has one counterpart and no name to record. |
| **Seat** | An isolated desktop that one checker owns: its own display, its own profile and its own client instances. Two checkers may run at the same time only on different seats. |
| **Item** | One verifiable behaviour, keyed in the registry (`TWIN-0001`, `PAR-0042`, …). |
| **Fork** | The recorded tool calls that put both legs into the item's starting state. |
| **Action** | The recorded tool calls that exercise the behaviour and capture the verdict. |
| **Evidence** | Fresh frames/logs written under `runs/<item>/` for this run. |
| **Gap** | A behavioural difference between the reference and the port. A gap is either fixed (`twin-verified`) or accepted and documented (`reference-verified`). |
| **Terminal** | `reference-verified` or `twin-verified`. Every other status is still open. |

The reference and port leg names are deployment details. `twin_verify.py`
reads them from the registry; `TWIN_COUNTERPART.md` names them for humans. The
defaults are `reference` and `port`. Registries that use concrete names (for
example `legacy-app`/`new-app`) declare them in the `legs` object.

## 2. Inputs

| Input | Default | Notes |
|---|---|---|
| Counterpart contract | `TWIN_COUNTERPART.md` at the repository root | Required. Names every reference checkout and the leg-specific commands, one section per counterpart. |
| Registry | `<repo>/TWIN-VERIFICATION.json` | One file in the repository root; override with `--registry` or `TWIN_REGISTRY`. |
| Evidence root | `<repo>/runs` | Override with `--runs` or `TWIN_RUNS`. |
| Seats | declared in the counterpart contract | The desktops a wave may drive; one checker per seat at a time. A repository without a desktop driver declares one seat and walks sequentially. |

The helpers find `<repo>` by looking for `TWIN-VERIFICATION.json` in the working
directory and above, then falling back to the git top level; `TWIN_ROOT` or
`--root` names it explicitly. Adopt the workflow by copying
[`templates/TWIN-VERIFICATION.json`](templates/TWIN-VERIFICATION.json) and
[`templates/TWIN-COUNTERPART.md`](templates/TWIN-COUNTERPART.md) to the
repository root and replacing their example item, legs and commands.

**Adopting a second counterpart.** The registry, helpers, evidence layout and
loop are counterpart-agnostic: they read leg names from the registry and every
concrete path, launch command and capture command from the counterpart
contract. Verifying against another reference program is therefore a
documentation change, not a workflow change. Add a section to
`TWIN_COUNTERPART.md` for the new counterpart, give its items a `counterpart`
field naming it, and walk them with the same queue. Only these cases need more
than the contract:

- the new reference drives a *different* port build or deployment shape, in
  which case it also needs its own seat;
- the new reference has no desktop at all, in which case it declares
  `mode: "single"` and uses the single-leg walk in §4.

Do not add a counterpart name, path or command to this folder.

## 3. Registry schema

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
      "fork": {
        "reference": [{ "tool": "shell", "params": { "cmd": "…" } }],
        "port": [{ "tool": "ui", "params": { "action": "open" } }]
      },
      "action": {
        "reference": [{ "tool": "shell", "params": { "cmd": "…" } }],
        "port": [{ "tool": "ui", "params": { "action": "click" } }]
      },
      "images": {
        "reference": ["runs/TWIN-0001/reference/20261118-120000-01-action.png"],
        "port": ["runs/TWIN-0001/port/20261118-120000-01-action.png"]
      },
      "acceptance": ["the title bar shows the same label and position"],
      "notes": "Any accepted difference goes here."
    }
  },
  "recipes": {},
  "gaps": []
}
```

- `fork` and `action` are optional; when present, each declared leg must have a
  non-empty call list.
- `images` is optional; when present, every leg list must be non-empty and
  index-aligned.
- `reference_images` is optional. Use it to record committed, dated, per-platform
  visual baselines (for example `windows`, `linux`, `mobile`, and optional
  `counterpart`), each with `captured_at`, `compression` (lossless), and `files`,
  so single-leg walks on another platform can compare directly against what the
  feature is expected to look like.
- `counterpart` is optional. It names which counterpart in the contract the
  item is walked against, so one queue can hold items from several references;
  omit it when there is only one. A `next` run does not group by it, so a
  checker is always told the batch's counterpart explicitly.
- `seats` is optional and names the isolated desktops a wave may use. The
  orchestrator never exceeds one checker per seat; a registry without seats is
  walked one checker at a time.
- `recipes` may carry reusable named sequences. `paired_with` and
  `also_covers` must resolve to another recipe.
- `gaps` is the global accepted-difference list; entries must be non-empty
  strings.
- Keep prose short. The registry is a ledger, not a report.

Validate it with:

```bash
python3 twin_verify.py check
python3 twin_verify.py check --evidence   # also require per-item run folders
```

Both helpers accept a full path, so these commands work from the twin folder or
from any other working directory (`python3 <twin-dir>/twin_verify.py check`).
The registry is looked up at the repository root, not next to the script.

## 4. Statuses

| Status | Meaning | Required evidence |
|---|---|---|
| `seeded` | Recorded, not yet walked. | none |
| `in-progress` | A checker is walking it. | none |
| `mismatch` | Walked; a gap is confirmed and not yet fixed. | port frames + run report |
| `fixing` | One fixer owns the item. | none |
| `blocked` | The item cannot be reached yet (environment/profile dependency). | run report |
| `wontfix` | Accepted but not closed as a twin match. | run report |
| `reference-verified` | The port matched the recorded reference; no code change. | port frames + run report |
| `twin-verified` | A gap was fixed and fresh reference + port legs match. | frames in both legs + run report + fix evidence |

`reference-verified` and `twin-verified` are the only terminal statuses. An
accepted difference is still `reference-verified` when the reference itself is
the accepted outcome; record the difference in `notes`/`gaps` and in the run
report.

### Single-leg walk

A registry with `"mode": "single"` (or a `legs` object that declares only
`port`) records one implementation and no counterpart. It is the same registry,
queue and evidence layout, with these differences:

- `legs` names the one leg: `{"port": "<evidence-folder name>"}`.
- `fork` and `action` are keyed by that leg name only, not by role names.
- No reference folder and no `TWIN_COUNTERPART.md`; `blocked` and `wontfix`
  need a run report but no frames.
- Every terminal item needs a `*-run.md` report. Frames are recommended for
  visual items and kept where a before/after comparison is the evidence; a
  single-leg item may record structured assertions, digests and UI dumps
  instead. `twin-verified` still requires frames in both legs.
- A registry-level `statuses` list may add `bug`, `fixed` and `verified`, and
  `terminal_statuses` decides when an item leaves the queue. The recommended
  terminal set for mapping a feature surface is:

  ```json
  "terminal_statuses": ["verified", "bug", "fixed", "blocked", "wontfix"]
  ```

  `seeded` -> `in-progress` -> `verified` (works) or `bug` (reproduced defect,
  documented in the repository's issue file). A later fixer moves `bug` ->
  `fixed`, and a fresh walk moves `fixed` -> `verified`.
- The evidence folder is `runs/<item>/<port-leg>/`; the run report records the
  exact tool chain so another agent can replay it.

## 5. Evidence layout

```
runs/
  TWIN-0001/
    reference/                     # reference frames for this item (may stay empty)
      20261118-120000-01-action.png
    port/                          # port frames for this item
      20261118-120000-01-action.png
    20261118-120000-run.md         # what ran, what was compared, verdict
    20261118-120000-run.json       # optional structured evidence
    20261118-120000-reference.log  # optional captured log
```

Rules:

- One folder per item; never `runs/<stamp>-<item>/`.
- Frames only under the two leg folders; logs and reports at the item root.
- Every filename starts with `YYYYmmdd-HHMMSS-` (local time), then a short label.
- The reference folder may stay empty for a `reference-verified` item; a
  `twin-verified` item must have fresh frames in both legs.
- `runs/` is transient and git-ignored. The registry is the durable verdict.
- **Committed reference images (optional, recommended for multi-platform repos):**
  repositories may commit latest verified screenshots outside `runs/` (grouped
  by platform such as `windows/`, `linux/`, `mobile/`, with capture dates in
  filenames and in `reference_images`) so single-leg walks on another OS (e.g.
  macOS) have an authoritative visual baseline. **Committed reference images
  must always be compressed losslessly** (for example lossless WebP or
  losslessly optimized PNG) and **must not require Git LFS**.
- Use `twin_item.sh` so timestamps and paths stay consistent (run it from this
  folder, or with its full path):

```bash
./twin_item.sh dir TWIN-0001
./twin_item.sh stamp
./twin_item.sh capture port TWIN-0001 01-action -- <capture-command-from-TWIN_COUNTERPART>
./twin_item.sh note TWIN-0001 run "compared title bar; matches"
```

## 6. The loop

The orchestrator owns the queue and the wave width. It never walks items itself.

1. **Pick / Claim.** `python3 twin_verify.py claim --by <seat>` atomically
   claims the first unclaimed non-terminal item under the registry file lock,
   sets its status to `in-progress`, and records `claimed_by`, `claimed_at`,
   and `claim_expires_at` (default TTL 1800s; `--ttl 0` disables expiry;
   `--counterpart <name>` filters by counterpart; `--steal` overrides an
   unexpired claim). Use `python3 twin_verify.py claim <ITEM> --by <seat>` to
   reserve a specific item, `release <ITEM> --by <seat>` to return an unfinished
   item to `seeded`, or `next --unclaimed` to peek without claiming. Transitioning
   an item to a terminal status (or `seeded`/`blocked`/`wontfix`) via
   `set-status` clears its claim automatically.
2. **Check.** Spawn one checker per available seat, using
   [`prompts/checker.md`](prompts/checker.md), capped at a small batch (10–12
   items) and told to stop at the first gap. Each checker gets its own seat and
   claims items with `--by <seat>`, so no two parallel checkers work on the same
   item or share a display, profile, or client instance. A registry with no seats
   or one seat walks one checker at a time.
3. **Fix.** If a checker finds a gap, it records `mismatch`, writes the run
   report, spawns exactly one nested fixer with
   [`prompts/fixer.md`](prompts/fixer.md), waits, verifies the fresh evidence,
   then stops. The fixer may set `twin-verified` only when both legs match.
4. **Repeat.** Claim the next unclaimed item (`claim --by <seat>`) until
   `claim` reports no claimable items remain.
5. **Close.** When `twin_verify.py check --evidence` is clean and every item is
   terminal, the walk is complete.

Before the first wave, the orchestrator runs the resource monitor from the
sibling `resource-gate/` folder (`../resource-gate/resource-monitor.sh`, see
that folder's `AGENTS.md`) and runs every heavy command through
`../resource-gate/run-resource-intensive-task.sh`. Queued heavy work is exempt
from the monitor; checkers should still avoid running heavy builds outside the
queue.

### 6.1 Seats, and why width is safe

A **seat** is one isolated desktop: its own display, its own application
profile directory and therefore its own client instances. Seats are what make
more than one checker safe, and they replace the older rule that only one
checker may exist at all.

- The counterpart contract names the seats and how to start one.
- A checker takes the seat it was given and touches nothing else. It never
  drives a display another checker holds, and never attaches to an app window
  it did not start.
- A seat's display must be started and held by that checker, because a display
  dies with the process that created it. A checker that finds its display
  already gone restarts it and redoes the item's fork rather than capturing
  into a dead display.
- The port and reference clients on one seat may be a single instance each.
  Two checkers on two seats each get their own pair; that is not the
  concurrency the old guard forbade.
- A wave's width is `min(seats, resource-gate recommendation)`.

## 7. Checker procedure

For each item, in order:

1. Read the item record, the recipes it references, the counterpart contract,
   and the relevant reference source or archived evidence. Read-only.
2. Establish the fork. Restart a client when profile state matters; replay the
   recorded `fork` calls rather than faking state, unless the item explicitly
   says otherwise.
3. Drive the action on the port leg with real input. Prefer one batched input
   sequence over many tiny calls.
4. Capture the verdict frame(s) under `runs/<item>/port/`. Capture the
   reference only when the item needs a fresh reference or the contract says
   to; never write into the counterpart checkout.
5. Compare:
   - frame vs. frame when a reference frame exists;
   - otherwise the recorded `acceptance` assertions plus the reference source
     and structured runtime state.
6. PASS → set `reference-verified` with
   `python3 twin_verify.py set-status <ID> reference-verified`, write
   `runs/<item>/<stamp>-run.md`, continue.
7. GAP → set `mismatch` the same way, write the run report with the symptom and
   the exact reproduction, spawn one fixer, wait, verify, then stop.

A checker does not edit product source and does not run the heavy build. The
fixer owns the source change and the fresh two-leg verification.

## 8. Fixer procedure

1. Read the item, the run report, the counterpart contract and the port's
   contributor rules.
2. Reproduce both legs at the same fork.
3. Fix the port. Keep the change minimal, cite the upstream/reference source in
   the touched files, and add a test or oracle check when the behaviour is
   testable.
4. Rebuild and restart the port client if the runtime loaded the old build.
5. Replay both legs, capture fresh frames in both leg folders, and write the
   run report (gap, fix, evidence).
6. Set `twin-verified` only when the fresh reference and port evidence match
   (`python3 twin_verify.py set-status <ID> twin-verified`). Otherwise leave it
   `fixing`/`mismatch` with the residual written down.

## 9. Comparison gate

- **Frames:** compare the same viewport/size. Use a diff helper when one is
  available; record `similarity = 100 * (1 - changed_fraction)` when a numeric
  diff is used.
- **Assertions:** when no frame exists, assert the recorded acceptance criteria
  and the reference-source behaviour. Include the structured state in the run
  report.
- **Tolerance:** differences that are accepted (font rendering, platform
  chrome, profile-dependent state) belong in `notes`/`gaps`; they are not a
  reason to loosen the gate silently.
- **Determinism:** restart from the same fork; do not reuse a state produced by
  a different item's action.

## 10. Guardrails

- One checker per seat, one client instance per leg per seat, one nested fixer
  per gap.
- Never drive a seat another checker holds, and never attach to a window you
  did not start.
- Never switch the repo's branch or worktree from inside a checker.
- Never edit the registry outside the item you are walking, except for the
  single `set-status` call.
- Never edit `runs/archive/**` or frozen reference evidence.
- Never run two heavy builds; use the resource gate's queue.
- Finish a checker run with a clean registry check and a short final reply:
  `seat=<seat> start=<id> next=<id> checked=<n> gap=<id|none> fixed=<yes|no|n/a>`.
