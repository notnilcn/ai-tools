#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
#
# peer.sh — drive the same repository on another machine over SSH.
#
# A "peer" is another checkout of the hosting repository on another machine
# (a Linux box next to a Windows one, a build server, a laptop). Every fact
# about a peer — host, user, checkout path, shell, environment prelude — lives
# in the hosting repository's `.peers.env`, never in this script.
#
# Usage:
#   peer.sh list                         configured peers
#   peer.sh setup NAME                   create a local key if needed, print what
#                                        to authorize on the peer, test the login
#   peer.sh check NAME                   login, OS and checkout state of the peer
#   peer.sh run NAME [--no-cd] (--stdin | --script FILE | -- CMD)
#                                        run CMD in the peer's checkout
#   peer.sh get NAME REMOTE [LOCAL]      copy a file/dir from the peer
#                                        (relative REMOTE = inside its checkout;
#                                        default LOCAL = runs dir)
#   peer.sh put NAME LOCAL REMOTE        copy a file/dir to the peer
#   peer.sh sync-runs NAME [ITEM]        pull runs/<ITEM> (or runs/) from peer
#                                        into local runs/
#   peer.sh git NAME [-- GIT_ARGS...]    compare HEAD, branch and dirty state
#                                        (or run git GIT_ARGS on both); exit 1
#                                        when HEADs differ
#   peer.sh both NAME [--label L] [--normalize CMD | --crlf] -- CMD
#                                        run CMD here and on the peer, save both
#                                        outputs and exit codes, diff them;
#                                        exit 1 when they differ
#
# CMD is a shell snippet in the peer's shell language: one argument is sent
# as written, several are quoted and joined (POSIX peers only).
#
# Environment:
#   PEERS_ROOT   hosting repository (default: the superproject of this
#                checkout, else the git top level of the current directory)
#   PEERS_ENV    config file (default: $PEERS_ROOT/.peers.env)
#   PEERS_RUNS   evidence dir for `get` and `both` (default from the config,
#                else $PEERS_ROOT/runs/peers)
set -euo pipefail

TOOLS_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

die() {
  printf 'peer.sh: %s\n' "$*" >&2
  exit 2
}

usage() { sed -n '4,38p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

resolve_root() {
  if [[ -n ${PEERS_ROOT:-} ]]; then
    printf '%s\n' "$PEERS_ROOT"
    return
  fi
  local super
  super=$(git -C "$TOOLS_DIR" rev-parse --show-superproject-working-tree 2>/dev/null || true)
  if [[ -n $super ]]; then
    printf '%s\n' "$super"
  elif git -C "$PWD" rev-parse --show-toplevel >/dev/null 2>&1; then
    git -C "$PWD" rev-parse --show-toplevel
  else
    git -C "$TOOLS_DIR" rev-parse --show-toplevel
  fi
}

ROOT=$(resolve_root)
ENV_FILE=${PEERS_ENV:-$ROOT/.peers.env}

load_env() {
  [[ -f $ENV_FILE ]] || die "no $ENV_FILE; copy $TOOLS_DIR/templates/peers.env there and fill it in"
  # shellcheck source=/dev/null
  . "$ENV_FILE"
  PEERS_RUNS=${PEERS_RUNS:-${PEERS_RUNS_DIR:-runs/peers}}
  [[ $PEERS_RUNS == /* || $PEERS_RUNS =~ ^[A-Za-z]: ]] || PEERS_RUNS=$ROOT/$PEERS_RUNS
}

# peer_var NAME FIELD [DEFAULT] — reads PEER_<NAME>_<FIELD> from the config.
peer_var() {
  local var="PEER_${1}_${2}"
  printf '%s' "${!var-${3-}}"
}

require_peer() {
  local name=$1
  [[ $name =~ ^[A-Za-z0-9_]+$ ]] || die "peer names are [A-Za-z0-9_]+: '$name'"
  [[ -n $(peer_var "$name" HOST) ]] || die "peer '$name' has no PEER_${name}_HOST in $ENV_FILE"
}

ssh_args() {
  local name=$1 key port
  key=$(peer_var "$name" KEY "${PEERS_KEY:-}")
  port=$(peer_var "$name" PORT)
  SSH_OPTS=(-o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=30
    -o StrictHostKeyChecking=accept-new)
  [[ -z $key ]] || SSH_OPTS+=(-i "${key/#\~/$HOME}")
  [[ -z $port ]] || SSH_OPTS+=(-p "$port")
  local user host
  user=$(peer_var "$name" USER)
  host=$(peer_var "$name" HOST)
  TARGET=${user:+$user@}$host
}

# remote_script NAME CD CMD — the script sent to the peer's shell on stdin, so
# no quoting survives two shells.
remote_script() {
  local name=$1 cd=$2 cmd=$3 kind repo prelude
  kind=$(peer_var "$name" SHELL_KIND posix)
  repo=$(peer_var "$name" REPO)
  prelude=$(peer_var "$name" PRELUDE)
  case $kind in
    posix)
      printf 'set -e\n'
      ((cd == 0)) || [[ -z $repo ]] || printf 'cd %q\n' "$repo"
      [[ -z $prelude ]] || printf '%s\n' "$prelude"
      printf 'set +e\n%s\n' "$cmd"
      ;;
    powershell)
      printf '$ErrorActionPreference = "Stop"\n'
      ((cd == 0)) || [[ -z $repo ]] || printf "Set-Location -LiteralPath '%s'\n" "${repo//\'/\'\'}"
      [[ -z $prelude ]] || printf '%s\n' "$prelude"
      printf '$ErrorActionPreference = "Continue"\n%s\nexit $LASTEXITCODE\n' "$cmd"
      ;;
    *) die "PEER_${name}_SHELL_KIND must be posix or powershell, not '$kind'" ;;
  esac
}

remote_shell() {
  local name=$1 kind
  kind=$(peer_var "$name" SHELL_KIND posix)
  if [[ $kind == powershell ]]; then
    peer_var "$name" REMOTE_SHELL "powershell -NoProfile -NonInteractive -Command -"
  else
    peer_var "$name" REMOTE_SHELL "bash -s"
  fi
}

# peer_exec NAME CD CMD — run CMD on the peer, streaming its output.
peer_exec() {
  local name=$1 cd=$2 cmd=$3
  ssh_args "$name"
  remote_script "$name" "$cd" "$cmd" | ssh "${SSH_OPTS[@]}" "$TARGET" "$(remote_shell "$name")"
}

join_cmd() {
  if (($# == 1)); then
    printf '%s' "$1"
  else
    local out="" arg
    for arg in "$@"; do out+=$(printf '%q ' "$arg"); done
    printf '%s' "${out% }"
  fi
}

remote_path() {
  local name=$1 path=$2 repo
  repo=$(peer_var "$name" REPO)
  if [[ $path == /* || $path =~ ^[A-Za-z]: || -z $repo ]]; then
    printf '%s' "$path"
  else
    printf '%s/%s' "${repo%/}" "$path"
  fi
}

scp_opts() {
  ssh_args "$1"
  SCP_OPTS=()
  local opt
  for opt in "${SSH_OPTS[@]}"; do
    [[ $opt == -p ]] && opt=-P
    SCP_OPTS+=("$opt")
  done
}

stamp() { date +%Y%m%d-%H%M%S; }

# --- commands ----------------------------------------------------------------

cmd_list() {
  local peers=${PEERS:-} name
  [[ -n $peers ]] || die "PEERS is empty in $ENV_FILE"
  for name in $peers; do
    ssh_args "$name"
    printf '%-12s %s:%s (%s)\n' "$name" "$TARGET" \
      "$(peer_var "$name" REPO)" "$(peer_var "$name" SHELL_KIND posix)"
  done
}

cmd_setup() {
  local name=$1 key
  require_peer "$name"
  key=$(peer_var "$name" KEY "${PEERS_KEY:-$HOME/.ssh/id_ed25519}")
  key=${key/#\~/$HOME}
  if [[ ! -f $key ]]; then
    mkdir -p -- "$(dirname -- "$key")"
    ssh-keygen -t ed25519 -N "" -C "peer-$(hostname)" -f "$key" -q
    printf 'created %s\n' "$key"
  fi
  ssh_args "$name"
  if ssh "${SSH_OPTS[@]}" -i "$key" "$TARGET" exit 0 2>/dev/null; then
    printf '%s: key login works\n' "$name"
    return 0
  fi
  local pub
  pub=$(cat "$key.pub")
  cat <<EOF
$name does not accept $key yet. Authorize this public key for $TARGET, either
by running this on the peer (no root needed; POSIX peer):

  mkdir -p ~/.ssh && chmod 700 ~/.ssh && touch ~/.ssh/authorized_keys && \\
  chmod 600 ~/.ssh/authorized_keys && \\
  grep -qxF '$pub' ~/.ssh/authorized_keys || echo '$pub' >> ~/.ssh/authorized_keys

or with ssh-copy-id while a password login still works:

  ssh-copy-id -i '$key.pub' $TARGET

An agent that can already run commands on the peer (for example through an
orchestrator's remote environment) may run the first block there itself.
Then rerun: peer.sh setup $name
EOF
  return 1
}

cmd_check() {
  local name=$1 kind
  require_peer "$name"
  kind=$(peer_var "$name" SHELL_KIND posix)
  if [[ $kind == powershell ]]; then
    peer_exec "$name" 1 '"os: Windows $([Environment]::OSVersion.Version)"; "cwd: $(Get-Location)"; git log -1 --format="head: %h %s"; git status --short --branch | Select-Object -First 1'
  else
    peer_exec "$name" 1 'echo "os: $(uname -srm)"; echo "cwd: $(pwd)"; git log -1 --format="head: %h %s"; git status --short --branch | head -1'
  fi
}

cmd_run() {
  local name=$1 cd=1 from_stdin=0 script_file=""
  shift
  require_peer "$name"
  while (($# > 0)); do
    case $1 in
      --no-cd) cd=0 ;;
      --stdin) from_stdin=1 ;;
      --script)
        (($# >= 2)) && [[ $2 != -- ]] || die "run: --script requires a file path"
        script_file=$2
        shift
        ;;
      --) shift; break ;;
      *) die "run: unexpected '$1' (put the command after --, or use --stdin / --script FILE)" ;;
    esac
    shift
  done
  if ((from_stdin)); then
    (($# == 0)) && [[ -z $script_file ]] || die "run: --stdin cannot be combined with --script or CMD"
    local cmd
    cmd=$(cat)
    peer_exec "$name" "$cd" "$cmd"
    return
  fi
  if [[ -n $script_file ]]; then
    (($# == 0)) || die "run: --script cannot be combined with CMD"
    [[ -f $script_file ]] || die "run: script not found: $script_file"
    local cmd
    cmd=$(cat -- "$script_file")
    peer_exec "$name" "$cd" "$cmd"
    return
  fi
  (($# > 0)) || die "run: no command after --"
  peer_exec "$name" "$cd" "$(join_cmd "$@")"
}

cmd_get() {
  local name=$1 remote=$2 local_path=${3:-}
  require_peer "$name"
  if [[ -z $local_path ]]; then
    local_path=$PEERS_RUNS/$name/files/
  fi
  if [[ $local_path == */ ]]; then
    mkdir -p -- "$local_path"
  else
    mkdir -p -- "$(dirname -- "$local_path")"
  fi
  scp_opts "$name"
  local rpath
  rpath=$(remote_path "$name" "$remote")
  scp -r -q "${SCP_OPTS[@]}" "$TARGET:$rpath" "$local_path"
  printf '%s\n' "$local_path"
}

cmd_put() {
  local name=$1 local_path=$2 remote=$3
  require_peer "$name"
  scp_opts "$name"
  local rpath
  rpath=$(remote_path "$name" "$remote")
  scp -r -q "${SCP_OPTS[@]}" "$local_path" "$TARGET:$rpath"
}

cmd_sync_runs() {
  local name=$1 item=${2:-}
  require_peer "$name"
  local src="runs" dst="$ROOT/runs"
  if [[ -n $item ]]; then
    src="runs/$item"
    dst="$ROOT/runs/$item"
  fi
  mkdir -p -- "$dst"
  scp_opts "$name"
  local rpath
  rpath=$(remote_path "$name" "$src")
  if command -v rsync >/dev/null 2>&1; then
    rsync -az -e "ssh ${SSH_OPTS[*]}" "$TARGET:$rpath/" "$dst/"
  else
    scp -r -q "${SCP_OPTS[@]}" "$TARGET:$rpath/." "$dst/"
  fi
  printf '%s\n' "$dst"
}

cmd_git() {
  local name=$1 local_head remote_head local_state remote_state
  shift
  require_peer "$name"
  if (($# > 0)); then
    [[ $1 != -- ]] || shift
    (($# > 0)) || die "git: no git arguments after --"
    printf '=== local ===\n'
    git -C "$ROOT" "$@"
    printf '=== %s ===\n' "$name"
    peer_exec "$name" 1 "git $(join_cmd "$@")"
    return
  fi
  local_head=$(git -C "$ROOT" rev-parse HEAD)
  local_state=$(git -C "$ROOT" status --short --branch | head -1)
  local dirty
  dirty=$(git -C "$ROOT" status --porcelain | wc -l | tr -d ' ')
  printf 'local  %s %s (%s changed)\n' "${local_head:0:10}" "$local_state" "$dirty"
  local out
  out=$(peer_exec "$name" 1 'git rev-parse HEAD; git status --short --branch | head -1; git status --porcelain | wc -l' | tr -d '\r')
  remote_head=$(sed -n 1p <<<"$out")
  remote_state=$(sed -n 2p <<<"$out")
  printf '%-6s %s %s (%s changed)\n' "$name" "${remote_head:0:10}" "$remote_state" "$(sed -n 3p <<<"$out" | tr -d ' ')"
  [[ $local_head == "$remote_head" ]] || {
    printf 'HEADs differ: sync through git (commit, push, pull) before comparing\n'
    return 1
  }
}

cmd_both() {
  local name=$1 label=run normalize="tr -d '\r'"
  shift
  require_peer "$name"
  while (($# > 0)); do
    case $1 in
      --label)
        (($# >= 2)) && [[ $2 != -- ]] || die "both: --label requires a value"
        label=$2
        shift
        ;;
      --normalize)
        (($# >= 2)) && [[ $2 != -- ]] || die "both: --normalize requires a filter command (or use --crlf)"
        normalize="tr -d '\r' | $2"
        shift
        ;;
      --crlf)
        normalize="tr -d '\r'"
        ;;
      --) shift; break ;;
      *) die "both: unexpected '$1' (put the command after --)" ;;
    esac
    shift
  done
  (($# > 0)) || die "both: no command after --"
  local cmd dir local_rc=0 remote_rc=0
  cmd=$(join_cmd "$@")
  dir=$PEERS_RUNS/$(stamp)-$label
  mkdir -p -- "$dir"
  printf '%s\n' "$cmd" >"$dir/command.txt"
  (cd "$ROOT" && bash -c "$cmd") >"$dir/local.raw" 2>&1 || local_rc=$?
  peer_exec "$name" 1 "$cmd" >"$dir/$name.raw" 2>&1 || remote_rc=$?
  printf '%s\n' "$local_rc" >"$dir/local.exit"
  printf '%s\n' "$remote_rc" >"$dir/$name.exit"
  bash -c "$normalize" <"$dir/local.raw" >"$dir/local.out"
  bash -c "$normalize" <"$dir/$name.raw" >"$dir/$name.out"
  local same=1
  if ! diff -u --label local --label "$name" "$dir/local.out" "$dir/$name.out" >"$dir/diff.txt"; then
    same=0
  fi
  [[ $local_rc == "$remote_rc" ]] || same=0
  printf 'exit: local=%s %s=%s\nevidence: %s\n' "$local_rc" "$name" "$remote_rc" "$dir"
  if ((same)); then
    printf 'MATCH\n'
  else
    printf 'DIFFER (first lines of %s):\n' "$dir/diff.txt"
    head -40 "$dir/diff.txt"
    return 1
  fi
}

# --- main --------------------------------------------------------------------

(($# > 0)) || { usage; exit 2; }
case $1 in
  -h | --help) usage; exit 0 ;;
esac
load_env
sub=$1
shift
case $sub in
  list) cmd_list ;;
  setup) (($# == 1)) || die "setup NAME"; cmd_setup "$1" ;;
  check) (($# == 1)) || die "check NAME"; cmd_check "$1" ;;
  run) (($# >= 1)) || die "run NAME -- CMD"; cmd_run "$@" ;;
  get) (($# >= 2)) || die "get NAME REMOTE [LOCAL]"; cmd_get "$@" ;;
  put) (($# == 3)) || die "put NAME LOCAL REMOTE"; cmd_put "$@" ;;
  sync-runs) (($# >= 1 && $# <= 2)) || die "sync-runs NAME [ITEM]"; cmd_sync_runs "$@" ;;
  git) (($# >= 1)) || die "git NAME [-- GIT_ARGS...]"; cmd_git "$@" ;;
  both) (($# >= 1)) || die "both NAME -- CMD"; cmd_both "$@" ;;
  *) usage >&2; die "unknown command: $sub" ;;
esac
