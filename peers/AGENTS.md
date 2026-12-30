<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Peers

Cross-machine helper (`peer.sh` / `peer.ps1`) for running commands over SSH, copying files,
comparing git state, and diffing outputs against another machine's checkout. Machine facts live
in git-ignored `.peers.env` at the repo root (override: `PEERS_ENV`), never in this folder.

## 1. Config & one-time access

1. Run `peer.sh list` and read `.peers.env` (checkout path, shell, prelude, and
   `PEER_<name>_NOTES` — follow those notes). If missing, copy `templates/peers.env` to
   `.peers.env` or ask the user for host/user/path.
2. Set up key-only SSH once: `tools/ai-tools/peers/peer.sh setup NAME` (creates
   `~/.ssh/id_ed25519` and prints `authorized_keys` lines if needed; never ask for/store
   passwords or try to gain root).

## 2. Commands

On Windows PowerShell, call `tools/ai-tools/peers/peer.ps1` (selects Git Bash cleanly).

```bash
P=tools/ai-tools/peers/peer.sh
$P check NAME                              # verify login, OS, checkout, HEAD
$P git NAME [-- status --short]            # compare HEAD (exit 1 on mismatch) or run git on both
$P run NAME -- 'cargo --version'           # run inside peer checkout after PRELUDE
$P run NAME --stdin <<'EOF'                # multi-line script without quoting issues
$P run NAME --script ./probe.sh            # run local script on peer
$P get NAME runs/x/frame.png               # -> runs/peers/NAME/files/
$P put NAME ./fixture.json /tmp/fixture.json
$P sync-runs NAME [ITEM]                   # pull runs/<ITEM> into local runs/
$P both NAME --label build -- 'cmd...'     # run on both + diff -> runs/peers/<stamp>-<label>/
```

- `both` exits 0 only when outputs and exit codes match. Use `--normalize CMD` only for genuine
  machine differences (paths/timings/hostnames), never to mask behaviour.
- Compare screenshots visually after `get`; don't rely on byte diffs across platforms.

## 3. Cross-machine QA

1. Require `peer.sh git NAME` to match HEAD — sync through git, never copy source files.
2. Build on both via each machine's normal entry point (respecting peer preludes/queues).
3. Compare with `both` or per-machine captures + `get` (use [`../twin/AGENTS.md`](../twin/AGENTS.md)
   for long checklists). Fix in shared source, commit, sync, rebuild both, retest failed items.

## Hard rules

- **Peer checkout is read-only unless user asked:** never commit, reset, stash, clean, or delete
  there; stop if peer has conflicting uncommitted work.
- **Follow peer rules:** obey `PEER_<name>_NOTES` and the peer repo's queue/agent rules.
- **No secrets or machine facts in git:** `.peers.env` and `runs/peers/` stay git-ignored; keys
  stay in `~/.ssh`.
