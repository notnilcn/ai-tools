<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Peers

Instructions for an agent that has to work on, or compare against, another
machine's checkout of this repository: a Linux box next to a Windows one, a
build server, a second laptop. One helper, [`peer.sh`](peer.sh), runs commands
there over SSH, copies files both ways, compares git state, and runs the same
command on both machines and diffs the results.

Nothing in this folder names a machine, user, path or repository. Those facts
live in the hosting repository's `.peers.env`.

## 1. Read the config first

`peer.sh` reads `.peers.env` at the hosting repository's root (override with
`PEERS_ENV`). Before driving a peer:

1. Run `peer.sh list` to see the configured peers.
2. Read `.peers.env` itself. It carries each peer's checkout path, shell,
   environment prelude, and `PEER_<name>_NOTES` (rules such as "shared with
   other agents" or "heavy work goes through the queue"). Follow those notes.

No `.peers.env`? Copy [`templates/peers.env`](templates/peers.env) to the
repository root as `.peers.env` and fill it in, or ask the user for the peer's
host, user and checkout path. Keep `.peers.env` git-ignored. Each machine has
its own, because each one names the *other* machines.

## 2. Get access once

```bash
tools/ai-tools/peers/peer.sh setup NAME
```

This creates `~/.ssh/id_ed25519` if it is missing and tests a key login. If the
peer refuses the key, it prints the exact lines to run on the peer. Those lines
append the public key to `~/.ssh/authorized_keys` and need no root.

- If you can already run commands on the peer by another route (for example an
  orchestrator that launches agents in that environment), run those lines there
  yourself, then rerun `setup`.
- Otherwise give the lines to the user.
- Never ask for, store or pass a password. Access is by key only.
- If the peer has no SSH server, installing one needs root. Hand the user the
  commands; do not try to get root.

## 3. Use

```bash
P=tools/ai-tools/peers/peer.sh
$P check NAME                         # login works? OS, checkout, HEAD
$P git NAME                           # same HEAD here and there? exit 1 if not
$P git NAME -- status --short         # run a git subcommand on both checkouts
$P run NAME -- 'cargo --version'      # runs inside the peer's checkout, after PRELUDE
$P run NAME --stdin <<'EOF'           # send a multi-line script on stdin (avoids quoting issues)
python3 -c 'print("hello")'
EOF
$P run NAME --script ./probe.sh       # send a local script file to the peer
$P get NAME runs/x/frame.png          # -> runs/peers/NAME/files/ (relative = in the checkout)
$P put NAME ./fixture.json /tmp/fixture.json
$P sync-runs NAME [ITEM]              # pull runs/<ITEM> (or runs/) into local runs/
$P both NAME --label build -- 'tools/build.sh --dry-run'
```

On Windows PowerShell, call `tools/ai-tools/peers/peer.ps1` instead of `bash`
so Git Bash is always selected (never `C:\Windows\System32\bash.exe`) and
complex scripts can be piped cleanly into `run NAME --stdin`.

- **Commands are snippets in the peer's shell.** POSIX peers get bash and
  Windows peers get PowerShell or Git Bash, as set in `.peers.env`. The script
  travels on stdin, so quoting survives. Pass one quoted argument for anything
  with pipes or `;`.
- **`both` is the parity check.** It runs the command in this checkout and in
  the peer's, and saves `command.txt`, `local.out`, `NAME.out`, both exit codes
  and `diff.txt` under `runs/peers/<stamp>-<label>/`. It exits 0 only when the
  outputs and exit codes match. `--normalize CMD` pipes both outputs through a
  filter first (carriage returns are always stripped), for example
  `--normalize "sed 's#\\\\#/#g'"` to unify path separators. Normalize only what
  is genuinely machine-specific (absolute paths, timings, hostnames); never
  normalize away the behaviour under test.
- **Images and other binary evidence.** Capture on each machine, then `get`
  the peer's files and compare them locally. View them yourself rather than
  trusting a byte diff: rendering differs across platforms.

## 4. Cross-machine QA

To prove that the builds on two machines behave the same:

1. `peer.sh git NAME` must report the same HEAD. If not, sync through git
   (commit, push, pull). Never copy source files between checkouts.
2. Build on both. Use each machine's normal build entry point, and run the
   peer's build through `run` so its prelude and resource rules apply.
3. Walk the behaviours one at a time with `both`, or with per-machine captures
   followed by `get`. Record each verdict.
   - For a long list, use the twin workflow ([`../twin/AGENTS.md`](../twin/AGENTS.md)).
     Treat the reference machine's build as the reference leg and this
     machine's as the port. Its registry then holds the durable verdicts and
     `runs/peers/` holds the evidence.
4. Fix a difference in the shared source, commit, sync, rebuild both, and rerun
   only the item that differed.

## Hard rules

- **The peer's checkout belongs to whoever works there.** Read freely. Do not
  commit, reset, stash, clean or delete there unless the user asked. Sync
  through git, and stop to report if the peer has uncommitted work that a pull
  would touch.
- **Respect the peer's own rules.** Follow `PEER_<name>_NOTES` and that
  repository's agent instructions on the peer, including any resource queue
  for heavy commands.
- **No secrets in the repository.** `.peers.env` holds host names and paths
  only, and stays git-ignored. Keys stay in `~/.ssh`.
- **Evidence is transient.** `runs/peers/` is git-ignored. Only verdicts go
  into committed files.
- **No machine facts here.** Hosts, users, paths and preludes belong in
  `.peers.env`.
