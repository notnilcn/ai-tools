<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Resource gate

Instructions for the orchestrating agent. The commands below need Linux or WSL:
they read `/proc` and use `flock`, which Git Bash on Windows does not have.

## 1. Before a wave of subagents

1. Define the limits once per repository (they are saved, so later waves reuse
   them):

   ```bash
   ./resource-monitor.sh --init --cpu-percent 85 --ram-percent 80 \
     --disk-percent 90 --streak 3 --claude-usage-percent 75 \
     --agy-usage-percent 75
   ```

   `--claude-usage-percent 75` is the Claude subscription gate: once the
   current 5-hour session reaches it, the monitor caps the recommendation at
   one Claude subagent. Use `0` to disable the gate.

   For stepped caps add `--claude-usage-tiers 0:3,30:2,60:1` (PERCENT:MAX
   pairs; the highest tier the session has reached sets the cap, so this
   runs 3 Claude subagents, 2 from 30% and 1 from 60%). The sample reports the
   active cap as `claude_usage_cap`. `none` clears the tiers.

   `--agy-usage-percent 75` is the same gate for Google Gemini. It polls
   `agy -p /usage` and caps agy subagents at one when either the five-hour or
   the weekly window reaches the percentage; `agy` reports what is left, so the
   monitor compares `100 - remaining`. Use `0` to disable it.

2. Start the monitor in the background before the first subagent:

   ```bash
   ./resource-monitor.sh --json --log .tmp/resource-monitor/monitor.log &
   ```

3. Read the newest sample. Spawn no more than its `parallel=` value
   (JSON: `recommended_parallel_subagents`) of subagents at a time, and check
   the newest sample again before every further wave.

   The sample also carries `claude_session_percent`,
   `claude_usage_limit_percent`, `claude_usage_reduced` and
   `claude_usage_error`. The gate is provider-specific: it only limits agents
   launched through the `claude` CLI. When `claude_usage_reduced` is true, run
   at most one Claude fixer at a time even if the resource recommendation is
   higher. Poll the percentage directly before a Claude wave with:

   ```bash
   claude -p "/usage"
   ```

   and read the `Current session:` line. The monitor polls at most once per
   `--claude-usage-interval` seconds (default 300), so do not run the command
   more often than the wave needs.

   The Gemini gate reports the same way through `agy_session_percent` (the
   five-hour window), `agy_weekly_percent`, `agy_usage_limit_percent`,
   `agy_usage_reduced` and `agy_usage_error`; both percentages are *used*
   shares, derived from what `agy` reports as remaining. When
   `agy_usage_reduced` is true, run at most one agy subagent at a time. Poll it
   directly before an agy wave with:

   ```bash
   agy -p "/usage"
   ```

   which prints one tab-separated line per window, for example
   `Gemini Models	Five Hour Limit Remaining	82%	<reset>`. The monitor polls at
   most once per `--agy-usage-interval` seconds (default 300).

4. On exit code 3 (pressure) or when the alert JSON appears:

   - stop spawning immediately;
   - read the alert JSON (default `.tmp/resource-monitor/alert.json`); it lists
     the offending processes, the limits, the queue state and the exact
     `required_action`;
   - kill only the process trees of the tasks you are stopping, after checking
     their cwd/command in the alert;
   - never kill the monitor, the monitor's ancestors, the orchestrator, or the
     queue holder (the alert lists them as protected);
   - resume only after two clean samples, halving the wave width.

The recommendation counts only unqueued work, so a queued build cannot make the
monitor blame the wave. Exit code 4 means another monitor already owns the
state directory; reuse that one instead of starting a second.

## 2. Resource-intensive commands

Every command that is heavy enough to disturb other agents (builds, tests,
codegen, asset packing, exports, benchmarks, emulators, headless runs) must run
through the queue, never directly:

```bash
./run-resource-intensive-task.sh --cmd -- <command> [args...]
./run-resource-intensive-task.sh --name <label> -- <command> [args...]
```

The queue is one-at-a-time across every worktree of the repository. Do not try
to run two of them: the second invocation waits, and `--status` shows who holds
the lock.

The repository's own list of such commands lives in
`RESOURCE_INTENSIVE_TASKS_CATALOGUE.md` at the repository root; `--list` prints
it. Copy [`templates/RESOURCE_INTENSIVE_TASKS_CATALOGUE.md`](templates/RESOURCE_INTENSIVE_TASKS_CATALOGUE.md)
to the repository root to start one.
