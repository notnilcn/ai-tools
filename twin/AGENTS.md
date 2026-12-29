<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Twin verification

Instructions for the orchestrating agent. These helpers are bash and Python 3;
they run on Linux, macOS, WSL and Git Bash on Windows.

A twin walk proves that one item of a **port** (the code under test) behaves
like its **reference** (the read-only implementation it is meant to match).
One item per checker, one comparison gate, one durable status.

The same registry and evidence layout also support a **single-leg walk**: the
implementation under test is driven and documented on its own, with no
counterpart. A single-leg registry sets `"mode": "single"` (or declares a
`legs` object with only `port`) and uses `prompts/feature-checker.md`; there is
no `TWIN_COUNTERPART.md` and no reference folder. Use it to map out a feature
surface before any fixer runs.

## Counterpart contract

The concrete counterpart is not part of this folder. Read the repository's
`TWIN_COUNTERPART.md`, at the repository root, before starting: it names every
reference checkout, the reference/port legs, the seats, how to inspect the
reference, and the repository-specific commands. Copy
[`templates/TWIN-COUNTERPART.md`](templates/TWIN-COUNTERPART.md) to the
repository root to create it. A single-leg registry does not need it; put the
launch, input and capture commands in the repository's own docs or in the
registry recipes instead.

A repository may verify one port against several references. That needs no
change here: add a section to `TWIN_COUNTERPART.md` per counterpart, group the
registry items with `counterpart`, and keep the same registry, evidence layout
and loop. WORKFLOW §2 "Adopting a second counterpart" lists the only two cases
that need more.

Nothing in this folder may hardcode those details: no paths, ports, window
titles, runtime flags, scene names or capture commands.

## Files

| Path | Purpose |
|---|---|
| [`WORKFLOW.md`](WORKFLOW.md) | The workflow: vocabulary, registry, statuses, evidence layout, checker/fixer loop and comparison gate. |
| [`twin_verify.py`](twin_verify.py) | Registry validator and queue helper: `check`, `next`, `claim`, `release`, `stats`, `list`, `set-status`, `set-action`. |
| [`twin_item.sh`](twin_item.sh) | Per-item evidence helper: `dir`, `stamp`, `capture`, `note`, `log`. |
| [`prompts/checker.md`](prompts/checker.md) | Prompt template for one sequential checker. |
| [`prompts/fixer.md`](prompts/fixer.md) | Prompt template for the single nested fixer a checker may spawn. |
| [`prompts/feature-checker.md`](prompts/feature-checker.md) | Prompt template for one single-leg feature checker. |
| [`prompts/feature-fixer.md`](prompts/feature-fixer.md) | Prompt template for a fixer working from a single-leg bug item. |
| [`templates/TWIN-VERIFICATION.json`](templates/TWIN-VERIFICATION.json) | Starter registry; copy it to the repository root and replace the legs/items. |
| [`templates/TWIN-COUNTERPART-MULTI.md`](templates/TWIN-COUNTERPART-MULTI.md) | Starter contract for a port verified against several counterparts, with seats. |
| [`templates/FEATURE-VERIFICATION.json`](templates/FEATURE-VERIFICATION.json) | Starter single-leg registry with no counterpart. |
| [`templates/TWIN-COUNTERPART.md`](templates/TWIN-COUNTERPART.md) | Starter counterpart contract; copy it to the repository root. |

Both helpers find the repository by looking for `TWIN-VERIFICATION.json` in the
working directory and above (then the git top level), so they can be run from
any directory. Override with `TWIN_ROOT`, `--root`, `--registry`, `--runs` or
`TWIN_RUNS`.

## Hard rules

- **The reference is read-only.** Never edit, build into, commit or clean the
  counterpart. Capture fresh reference evidence only when the workflow says so.
- **One checker per seat.** A seat is an isolated desktop (its own display and
  profile); two checkers may run at once only on different seats, and no two
  checkers ever share a display or a client instance. A repository that
  declares no seats, or one seat, walks one checker at a time.
- **At most one nested fixer per gap.** The checker stops the walk, spawns one
  fixer, waits for it, verifies the result, then stops.
- **Two terminal statuses only:** `reference-verified` (the port matched the
  recorded reference without a code change) and `twin-verified` (a gap was
  fixed and fresh reference + port legs match). A single-leg registry declares
  its own terminal statuses; the recommended set is `verified`, `bug`, `fixed`,
  `blocked` and `wontfix`.
- **The registry is the durable verdict; committed reference images are lossless.**
  Transient run frames and run reports live under the git-ignored `runs/` tree.
  When a repository commits visual reference images for cross-platform or
  single-leg comparisons (for example `windows`, `linux`, and `mobile` baselines
  with capture dates), **every committed reference image must be compressed
  losslessly** (such as lossless WebP or losslessly optimized PNG) and **must
  not require Git LFS**.
- **No repository-specific facts here.** They belong in the repository's
  `TWIN_COUNTERPART.md` or its own docs.

Start with [`WORKFLOW.md`](WORKFLOW.md).
