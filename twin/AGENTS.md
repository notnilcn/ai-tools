<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Twin verification

Orchestrator guide for bash/Python 3 twin verification (Linux, macOS, WSL, Git Bash).
Proves one behaviour at a time of a **port** against a read-only **reference** (or maps a
port alone in `"mode": "single"` with no counterpart).

## Contract & lookup

- Read the repository's root `TWIN_COUNTERPART.md` (not needed in single-leg mode) for
  counterpart paths, legs, seats, and commands. Multi-counterpart repos add one section per
  counterpart and set `counterpart` on items.
- Never hardcode repo paths, ports, or commands in this folder.
- Helpers auto-locate the repo root via `TWIN-VERIFICATION.json` (override with `--root`,
  `--registry`, `--runs` or `TWIN_ROOT`/`TWIN_REGISTRY`/`TWIN_RUNS`).
- Registries grow large: use `twin_verify.py show <ID>` / `next` / `list` instead of reading
  the entire JSON file.

## Files

| Path | Purpose |
|---|---|
| [`WORKFLOW.md`](WORKFLOW.md) | Vocabulary, registry schema, statuses, evidence layout, checker/fixer loop, gates. |
| [`twin_verify.py`](twin_verify.py) | Registry CLI: `check`, `next`, `claim`, `release`, `stats`, `list`, `show`, `set-status`, `set-action`. |
| [`twin_item.sh`](twin_item.sh) | Per-item evidence helper: `dir`, `stamp`, `capture`, `note`, `log`. |
| `prompts/{checker,fixer,feature-checker,feature-fixer}.md` | Subagent prompt templates (dual-leg and single-leg). |
| `templates/{TWIN-VERIFICATION,FEATURE-VERIFICATION}.json` | Starter registries. |
| `templates/{TWIN-COUNTERPART,TWIN-COUNTERPART-MULTI}.md` | Starter counterpart contracts. |

## Hard rules

- **Reference is read-only:** never edit, build into, commit, or clean a counterpart checkout.
- **One checker per seat:** parallel checkers run only on distinct isolated seats (display +
  profile); without seats (or with one seat), run one checker at a time.
- **One nested fixer per gap:** checker stops on first gap, spawns one fixer, verifies, stops.
- **Terminal statuses:** `reference-verified` (matched without code change) or `twin-verified`
  (fixed + fresh match in both legs). Single-leg registries declare their own (recommended:
  `verified`, `bug`, `fixed`, `blocked`, `wontfix`).
- **Durable ledger, lossless baselines:** `runs/` is transient and git-ignored. Any committed
  visual baselines (`reference_images` with capture dates) must use **lossless compression**
  (lossless WebP or optimized PNG) with **no Git LFS**.
- **Repo-agnostic folder:** keep repo-specific facts in `TWIN_COUNTERPART.md` or repo docs.

Full procedure: [`WORKFLOW.md`](WORKFLOW.md).
