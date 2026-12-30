<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Resource gate

Orchestrator guide (Linux or WSL: requires `/proc` and `flock`).

## 1. Wave resource monitor

1. Save limits once per repository (reused by later waves):
   ```bash
   ./resource-monitor.sh --init --cpu-percent 85 --ram-percent 80 \
     --disk-percent 90 --streak 3 --claude-usage-percent 75 --agy-usage-percent 75
   ```
   - `--claude-usage-percent 75` (0 disables): caps `claude` CLI subagents at 1 once the 5h
     session reaches 75%. Optional stepped caps: `--claude-usage-tiers 0:3,30:2,60:1` (`none`
     clears; reported as `claude_usage_cap`). Direct check: `claude -p "/usage"`.
   - `--agy-usage-percent 75` (0 disables): polls `agy -p /usage` (converts remaining% to used%)
     and caps `agy` subagents at 1 when 5h or weekly window hits the limit. Both poll at most
     once per `--{claude,agy}-usage-interval` seconds (default 300).

2. Start in background before spawning subagents:
   ```bash
   ./resource-monitor.sh --json --log .tmp/resource-monitor/monitor.log &
   ```
   Exit `4` means another monitor already owns the state dir — reuse it.

3. Before each wave/spawn, read the newest sample:
   - Never exceed `recommended_parallel_subagents` (`parallel=`).
   - If `claude_usage_reduced` (or `agy_usage_reduced`) is true, cap that provider at 1 subagent.
   - Queued work (`KHVN_CPU_QUEUE_HELD=1` / `RESOURCE_QUEUE_HELD=1`) is excluded from accounting.

4. On exit `3` (pressure) or alert JSON (`.tmp/resource-monitor/alert.json`):
   - Stop spawning immediately and read the alert (`required_action`, offending PIDs, protected
     PIDs).
   - Kill only the process trees of stopped tasks (verify `cwd`/`cmd` first; never kill the
     monitor, its ancestors, the orchestrator, or the queue holder).
   - Resume at half width only after two clean samples.

## 2. Resource-intensive queue

Serialize all heavy commands (builds, tests, codegen, bundling, benchmarks, emulators, headless
browsers) across every worktree — never run two concurrently:

```bash
./run-resource-intensive-task.sh --cmd -- <command> [args...]
./run-resource-intensive-task.sh --name <label> -- <command> [args...]
./run-resource-intensive-task.sh --status   # check holder
./run-resource-intensive-task.sh --list     # prints repo's RESOURCE_INTENSIVE_TASKS_CATALOGUE.md
```

Copy [`templates/RESOURCE_INTENSIVE_TASKS_CATALOGUE.md`](templates/RESOURCE_INTENSIVE_TASKS_CATALOGUE.md)
to the repository root to define repo-specific heavy commands.
