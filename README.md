<!-- SPDX-License-Identifier: GPL-3.0-only -->
# ai-tools

Three agent workflows that can be dropped into an existing repository. Nothing
here is specific to one project: the repository-specific facts live in files at
the root of the repository that adopts the workflows.

| Folder | Purpose |
|---|---|
| [`resource-gate/`](resource-gate/AGENTS.md) | Serializes resource-heavy commands and gates waves of parallel subagents on CPU, RAM, disk pressure, Claude session usage and Gemini (`agy`) usage (Linux or WSL). |
| [`twin/`](twin/AGENTS.md) | Proves one behaviour at a time of a port against a read-only reference, with a durable registry and per-item evidence. The same registry also runs a single-leg feature walk with no counterpart. |
| [`peers/`](peers/AGENTS.md) | Runs commands, copies files and compares results on another machine's checkout of the same repository over SSH, for cross-machine (for example Windows vs Linux) QA. Configured per machine by a git-ignored `.peers.env`. |

Start with the folder's `AGENTS.md`; it is written to be read and followed by an
agent. `WORKFLOW.md` in `twin/` holds the full procedure.

## Adopt

1. Clone this repository into the target repository, for example at
   `tools/ai-tools` (any depth works; the scripts find the hosting repository
   themselves).
2. Copy the templates to the target repository's root and fill them in:
   - `resource-gate/templates/RESOURCE_INTENSIVE_TASKS_CATALOGUE.md` →
     `RESOURCE_INTENSIVE_TASKS_CATALOGUE.md`
   - `twin/templates/TWIN-COUNTERPART.md` → `TWIN_COUNTERPART.md` (twin only)
   - `twin/templates/TWIN-VERIFICATION.json` → `TWIN-VERIFICATION.json` (twin
     only; or let `twin_verify.py` report that it is missing)
   - `peers/templates/peers.env` → `.peers.env`, git-ignored (peers only; each
     machine keeps its own)
3. Define the resource limits once:
   `resource-gate/resource-monitor.sh --init --cpu-percent 85 --ram-percent 80 --disk-percent 90 --streak 3`

Nothing is installed and nothing is generated: the folders are the tool.

## Requirements

- `resource-gate`: bash, coreutils, `flock` (util-linux), `df`, `git`; Linux or
  WSL.
- `twin`: bash (POSIX helpers) plus Python 3 (registry tool); Linux, macOS,
  WSL or Git Bash on Windows. The twin helpers
  work on any repository whose evidence is captured by shell commands.
- `peers`: bash, OpenSSH client (`ssh`, `scp`, `ssh-keygen`), `git`, `diff`;
  Linux, macOS, WSL or Git Bash on Windows. The peer needs an SSH server.

## Windows

There are no PowerShell ports. `twin` and `peers` run as they are in Git Bash.
`resource-gate` reads `/proc` and needs `flock`, so on Windows run it under WSL.
