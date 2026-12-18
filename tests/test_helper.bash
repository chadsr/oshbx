#!/usr/bin/env bash
export BATS_LIB_PATH="${BATS_LIB_PATH:-/usr/lib/bats}"
bats_load_library bats-support
bats_load_library bats-assert
bats_load_library bats-file

TESTS_DIR="$(cd -- "${BASH_SOURCE[0]%/*}" && pwd)"
ROOT="${TESTS_DIR%/*}"
OSHBX="$ROOT/oshbx"

# The same fallbacks as the entry point, for a suite that runs wherever oshbx does.
command -v sha256sum >/dev/null || sha256sum() { shasum -a 256 "$@"; }
# shellcheck disable=SC2120  # the helper calls it on standard input alone
command -v sha1sum >/dev/null || sha1sum() { shasum -a 1 "$@"; }
# The mode, the inode and the kind of a file: the stat of BSD answers -f where that of GNU answers -c.
file_mode() { stat -c %a -- "$@" 2>/dev/null || stat -f %Lp -- "$@"; }
file_inode() { stat -c %i -- "$@" 2>/dev/null || stat -f %i -- "$@"; }
file_kind() { { stat -c %F -- "$@" 2>/dev/null || stat -f %HT -- "$@"; } | tr '[:upper:]' '[:lower:]'; }
# Edit a file in place. The sed of BSD requires an extension after -i, which leaves a backup to remove.
sed_i() {
  local file="${*: -1}"
  sed -i.bak "$@" && rm -f -- "${file}.bak"
}

common_setup() {
  # Physical, like the paths oshbx prints.
  BATS_TEST_TMPDIR="$(cd -- "$BATS_TEST_TMPDIR" && pwd -P)"
  export HOME="$BATS_TEST_TMPDIR/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" TMPDIR="$BATS_TEST_TMPDIR/tmp"
  mkdir -p -- "$HOME" "$XDG_CONFIG_HOME" "$XDG_STATE_HOME" "$TMPDIR"
  OSHBX_CFG="$XDG_CONFIG_HOME/oshbx"
  OSHBX_STATE_DIR="$XDG_STATE_HOME/oshbx-sync"
  export OSHBX_TEST_ROOT="$BATS_TEST_TMPDIR/sandbox" OSHBX_TEST_SBOX="$BATS_TEST_TMPDIR/sandboxes"
  mkdir -p -- "$OSHBX_TEST_ROOT" "$OSHBX_TEST_SBOX"
  export MOCK_LOG="$BATS_TEST_TMPDIR/calls.log"
  : >"$MOCK_LOG"
  export PATH="$TESTS_DIR/bin:$PATH"
  local mock
  # podman stands for the docker mock linked under that name. It logs the name of each call.
  for mock in openshell docker podman pass openspec mise; do
    [[ "$(command -v "$mock")" == "$TESTS_DIR/bin/$mock" ]] || fail "mock $mock is not first in PATH"
  done
  unset CLAUDE_CONFIG_DIR PASSWORD_STORE_DIR
  # Leave the repo dir so tools like mise never pick up the repo's own config files.
  cd -- "$BATS_TEST_TMPDIR" || fail "cannot enter $BATS_TEST_TMPDIR"
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
  export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@test GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@test
}

# Put a basename first on PATH that answers the directory for dir/., as some coreutils do.
basename_drops_trailing_dot() {
  local real
  real="$(command -v basename)"
  mkdir -p -- "$BATS_TEST_TMPDIR/bin"
  {
    echo '#!/usr/bin/env bash'
    # shellcheck disable=SC2016  # the stub runs this
    echo 'p="${*: -1}"'
    # shellcheck disable=SC2016  # the stub runs this
    echo 'while [[ "$p" == */ ]]; do p="${p%/}"; done'
    # shellcheck disable=SC2016  # the stub runs this
    echo 'if [[ "$p" == */. ]]; then p="${p%/.}"; echo "${p##*/}"; else exec "'"$real"'" "$@"; fi'
  } >"$BATS_TEST_TMPDIR/bin/basename"
  chmod +x "$BATS_TEST_TMPDIR/bin/basename"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

oshbx() { (cd -- "$1" && bash "$OSHBX" "${@:2}"); }
sb() { echo "$OSHBX_TEST_ROOT/$(basename -- "$1")"; }
# BSD readlink -f needs the last component to exist. The parent alone goes through it.
real_path() {
  [[ "$1" == /* ]] || set -- "$PWD/$1"
  echo "$(readlink -f -- "${1%/*}")/${1##*/}"
}
sb_name() {
  local top
  top="$(real_path "$1")"
  printf 'osb-%s-%s' "$(printf '%s' "$(basename -- "$top")" | cut -c1-5)" "$(printf '%s' "$top" | sha1sum | cut -c1-8)"
}
made_sandbox() {
  local name
  name="$(sb_name "$1")"
  touch "$OSHBX_TEST_SBOX/$name"
  mkdir -p -- "$OSHBX_STATE_DIR"
  printf 'dir=%s\ntarget=/sandbox/%s\nbranch=\nhost_head=\nbase_tree=\n' "$(real_path "$1")" \
    "$(basename -- "$1")" >"$OSHBX_STATE_DIR/$name.env"
  printf 'oshbx-sync=/sandbox/%s\n' "$(basename -- "$1")" >"$OSHBX_TEST_SBOX/$name.annotations"
}
gone_checkout_state() {
  local tree=4b825dc642cb6eb9a060e54bf8d69288fbee4904
  printf 'dir=%s/gone\ntarget=/sandbox/mine-a\nbase_tree=%s\n' "$BATS_TEST_TMPDIR" "$tree" \
    >"$OSHBX_STATE_DIR/$(sb_name "$1").mine-a.env"
}
wt_tree() {
  local index
  index="$(mktemp)"
  # Remove the empty temp file so git creates a fresh index.
  rm -f -- "$index"
  GIT_INDEX_FILE="$index" git -C "$1" add -A
  GIT_INDEX_FILE="$index" git -C "$1" write-tree
  rm -f -- "$index"
}
# Create a committed repo $1, or $FORMAT when given, with files $2.. and push it to a mock sandbox.
project() {
  local d="$BATS_TEST_TMPDIR/$1" f
  local -a init=()
  [[ -z "${FORMAT:-}" ]] || init=(--object-format="$FORMAT")
  git init -q -b main "${init[@]}" "$d"
  git -C "$d" commit -q --allow-empty -m init
  for f in "${@:2}"; do
    mkdir -p -- "$d/$(dirname -- "$f")"
    printf '%s\n' "$f" >"$d/$f"
  done
  git -C "$d" add -A
  git -C "$d" commit -qm files
  made_sandbox "$d"
  oshbx "$d" push
}

use_bundled() {
  local kind="$1" name="$2"
  [[ "$kind" == agent || "$kind" == plugin || "$kind" == base ]] || fail "use_bundled: agent, plugin or base"
  mkdir -p -- "$OSHBX_CFG/${kind}s"
  cp -R -- "$ROOT/${kind}s/$name" "$OSHBX_CFG/${kind}s/$name"
}
# The bundled provider plugins, by name and not by a glob: another plugin may hold a profile.yaml next to a layer.
# Rows hold name|variable|auth_style|header|host|path|binaries, with an empty path where the host serves that API alone.
# shellcheck disable=SC2034  # the tests read it
PROVIDER_PLUGINS=(
  'anthropic|ANTHROPIC_API_KEY|header|x-api-key|api.anthropic.com||/usr/local/bin/claude, /usr/local/bin/opencode'
  'zai-coding-plan|ZAI_CODING_PLAN_API_KEY|bearer|authorization|api.z.ai||/usr/local/bin/opencode'
  'openai|OPENAI_API_KEY|bearer|authorization|api.openai.com||/usr/local/bin/opencode'
  'opencode-console|OPENCODE_API_KEY|bearer|authorization|opencode.ai|/inference/**|/usr/local/bin/opencode'
  'ollama-cloud|OLLAMA_API_KEY|bearer|authorization|ollama.com|/v1/**|/usr/local/bin/opencode'
  'zai|ZAI_API_KEY|bearer|authorization|api.z.ai|/api/paas/v4/**|/usr/local/bin/opencode'
)
stub_agent() {
  local name="$1"
  shift
  ((${#})) || set -- "$name"
  mkdir -p -- "$OSHBX_CFG/agents/$name"
  printf '# shellcheck shell=bash\noshbx_agent' >"$OSHBX_CFG/agents/$name/plugin.sh"
  printf ' %q' "$@" >>"$OSHBX_CFG/agents/$name/plugin.sh"
  printf '\n' >>"$OSHBX_CFG/agents/$name/plugin.sh"
}
write_plugin() {
  mkdir -p -- "$OSHBX_CFG/plugins/$1"
  cat >"$OSHBX_CFG/plugins/$1/plugin.sh"
}
agent_binary() {
  local name="$1"
  shift
  mkdir -p -- "$BATS_TEST_TMPDIR/bin"
  {
    printf '#!/usr/bin/env bash\n'
    printf '%s\n' "$@"
  } >"$BATS_TEST_TMPDIR/bin/$name"
  chmod +x "$BATS_TEST_TMPDIR/bin/$name"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}
# Leave a Unix socket file at $1: git's own daemon makes it, killed before it can clean up.
socket_file() {
  local dir pid i
  dir="$(mktemp -d "$BATS_TEST_TMPDIR/socket.XXXXXX")"
  git credential-cache--daemon "$dir/socket" >/dev/null &
  pid=$!
  for ((i = 0; i < 100; i++)); do
    [[ -S "$dir/socket" ]] && break
    sleep 0.1
  done
  kill -9 "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  [[ -S "$dir/socket" ]] || fail "git credential-cache--daemon made no socket file"
  mv -- "$dir/socket" "$1"
  rmdir -- "$dir"
}
configured() {
  local d="$BATS_TEST_TMPDIR/$1" cfg="$XDG_CONFIG_HOME/openshell"
  git init -q -b main "$d"
  mkdir -p -- "$cfg/profiles" "$OSHBX_STATE_DIR"
  printf 'id: one\n' >"$cfg/profiles/one.yaml"
  printf 'id: two\n' >"$cfg/profiles/two.yaml"
  sha256sum "$cfg"/profiles/*.yaml >"$OSHBX_STATE_DIR/profiles.sha256"
  made_sandbox "$d"
  touch "$OSHBX_TEST_SBOX/provider-one" "$OSHBX_TEST_SBOX/provider-two"
}
ready() {
  local d="$BATS_TEST_TMPDIR/$1" f
  configured "$1"
  git -C "$d" commit -q --allow-empty -m init
  for f in "${@:2}"; do
    mkdir -p -- "$d/$(dirname -- "$f")"
    printf '%s\n' "$f" >"$d/$f"
  done
  if ((${#} > 1)); then
    git -C "$d" add -A
    git -C "$d" commit -qm files
  fi
  stub_agent a
  use_bundled base alpine
  use_bundled plugin docker
}
assembled_policy() { echo "$OSHBX_TEST_SBOX/policy.yaml"; }
state_of() { sed -n "s/^$2=//p" "$OSHBX_STATE_DIR/$(sb_name "$1").env"; }
edited() {
  oshbx "$1" push
  echo agent >>"$(sb "$1")/a"
}
pulled_before_replaced() {
  awk '/^openshell sandbox download/{p = 1} /^openshell sandbox delete/{if (!p) exit 1; p = 0}' "$MOCK_LOG"
}

mounts() { grep '^openshell sandbox create ' "$MOCK_LOG" | tail -n 1 | grep -o -E '\{"type":"volume"[^}]*\}'; }
mount_entry() { printf '{"type":"volume","source":"%s","target":"%s","read_only":%s}' "$1" "$2" "${3:-false}"; }
checkout_mount() { mount_entry "$(sb_name "$1")-checkout" "/sandbox/$(basename -- "$1")"; }

assert_not_called() {
  run grep "^$1" "$MOCK_LOG"
  assert_failure
}
forget_calls() { : >"$MOCK_LOG"; }

# Make OpenShell list the sandbox of $1 alone: annotated with repository $2, in phase $3.
listed() {
  local list
  list="$(jq -nc --arg name "$(sb_name "$1")" --arg repo "${2:-$1}" --arg phase "${3:-Stopped}" \
    '{sandboxes:[{name: $name, annotations:{"oshbx-repo": $repo}, phase: $phase}]}')"
  export MOCK_SANDBOX_LIST="$list"
}

calls() { grep -E "$1" "$MOCK_LOG"; }
# Assert through an extended regular expression. bats-file assert_file_contains takes a basic one alone.
assert_file_matches() {
  grep -qE -- "$2" "$1" && return 0
  {
    echo "-- no line of the file matches the regex --"
    echo "path : $1"
    echo "regex : $2"
    echo "-- file content --"
    cat -- "$1"
    echo "--"
  } | fail
}
assert_matches() { [[ "$1" =~ $2 ]] || fail "expected '$1' to match '$2'"; }

# Wrapper factories below create a temporary git or cp shim and print its directory for PATH.

state_unwritable_after_apply() {
  local bin="$BATS_TEST_TMPDIR/bin"
  mkdir -p -- "$bin"
  # shellcheck disable=SC2016  # the stub runs this
  printf '#!/usr/bin/env bash\n[[ "$3 $4" == "apply --whitespace=nowarn" ]] && mkdir -p -- "%s/%s.env.tmp"\n' \
    "$OSHBX_STATE_DIR" "$(sb_name "$1")" >"$bin/git"
  printf 'exec "%s" "$@"\n' "$(command -v git)" >>"$bin/git"
  chmod +x "$bin/git"
  printf '%s\n' "$bin"
}
git_apply_killed_after_first_file() {
  local bin="$BATS_TEST_TMPDIR/bin"
  mkdir -p -- "$bin"
  local real
  real="$(command -v git)"
  # shellcheck disable=SC2016  # the stub runs this
  printf '#!/usr/bin/env bash\nif [[ "$3 $4" == "apply --whitespace=nowarn" ]]; then\n' >"$bin/git"
  # shellcheck disable=SC2016  # the stub runs this
  printf '  "%s" -c core.autocrlf=false apply --include=a --whitespace=nowarn "${@:5}"; exit 130; fi\n' \
    "$real" >>"$bin/git"
  printf 'exec "%s" "$@"\n' "$real" >>"$bin/git"
  chmod +x "$bin/git"
  printf '%s\n' "$bin"
}
git_apply_killed_blocking() {
  local bin="$BATS_TEST_TMPDIR/bin"
  mkdir -p -- "$bin"
  local real
  real="$(command -v git)"
  # shellcheck disable=SC2016  # the stub runs this
  printf '#!/usr/bin/env bash\nif [[ "$3 $4" == "apply --whitespace=nowarn" ]]; then\n' >"$bin/git"
  # shellcheck disable=SC2016  # the stub runs this
  printf '  "%s" -c core.autocrlf=false apply --include=%s --whitespace=nowarn "${@:5}"\n' "$real" "$2" >>"$bin/git"
  printf '  rm -f -- "%s"; mkdir -p -- "%s/blocker"; printf x >"%s/blocker/f"; exit 130; fi\nexec "%s" "$@"\n' \
    "$2" "$2" "$2" "$real" >>"$bin/git"
  chmod +x "$bin/git"
  printf '%s\n' "$bin"
}
git_apply_skips() {
  local bin="$BATS_TEST_TMPDIR/bin" real
  mkdir -p -- "$bin"
  real="$(command -v git)"
  # shellcheck disable=SC2016  # the stub runs this
  printf '#!/usr/bin/env bash\n[[ "$3 $4" == "apply --whitespace=nowarn" ]] || exec "%s" "$@"\n' "$real" >"$bin/git"
  # shellcheck disable=SC2016  # the stub runs this
  printf '  "%s" -c core.autocrlf=false apply --exclude=%s --whitespace=nowarn "${@:5}"\n' "$real" "$2" >>"$bin/git"
  chmod +x "$bin/git"
  printf '%s\n' "$bin"
}
git_apply_stops() {
  local bin="$BATS_TEST_TMPDIR/bin" real p
  mkdir -p -- "$bin"
  real="$(command -v git)"
  # shellcheck disable=SC2016  # the stub runs this
  printf '#!/usr/bin/env bash\n[[ "$3 $4" == "apply --whitespace=nowarn" ]] || exec "%s" "$@"\nexclude=()\n' \
    "$real" >"$bin/git"
  for p in "$@"; do printf 'exclude+=(--exclude=%q)\n' "$p" >>"$bin/git"; done
  # shellcheck disable=SC2016  # the stub runs this
  printf '  "%s" -c core.autocrlf=false apply "${exclude[@]}" --whitespace=nowarn "${@:5}"\n  exit 130\n' "$real" \
    >>"$bin/git"
  chmod +x "$bin/git"
  printf '%s\n' "$bin"
}
git_locking_index() {
  local bin="$BATS_TEST_TMPDIR/bin"
  mkdir -p -- "$bin"
  # shellcheck disable=SC2016  # the stub runs this
  printf '#!/usr/bin/env bash\n[[ "$*" != "update-index -z --index-info" ]] || touch "$PWD/.git/index.lock"\n' \
    >"$bin/git"
  printf 'exec "%s" "$@"\n' "$(command -v git)" >>"$bin/git"
  chmod +x "$bin/git"
  printf '%s\n' "$bin"
}
cp_drops_a() {
  local bin="$1" real
  real="$(command -v cp)"
  printf '#!/usr/bin/env bash\n' >"$bin/cp"
  # shellcheck disable=SC2016  # the stub runs this
  [[ -z "$2" ]] || printf '[[ "$3" != */before/x/a ]] || exit 1\n' >>"$bin/cp"
  # shellcheck disable=SC2016  # the stub runs this
  printf '"%s" "$@" && { [[ "$3" != */before/x ]] || rm -f -- "$4/a"; }\n' "$real" >>"$bin/cp"
  chmod +x "$bin/cp"
}

sub_project() {
  local d="$BATS_TEST_TMPDIR/$1" sub="$BATS_TEST_TMPDIR/$1-sub" f path="${SUB:-sub}"
  git init -q -b main "$sub"
  printf 'f\n' >"$sub/f"
  printf 'g\n' >"$sub/g"
  git -C "$sub" add -A
  git -C "$sub" commit -qm init
  git init -q -b main "$d"
  git -C "$d" commit -q --allow-empty -m init
  git -C "$d" -c protocol.file.allow=always submodule add -q "$sub" "$path" >/dev/null 2>&1
  printf 'a\n' >"$d/a"
  for f in "${@:2}"; do
    mkdir -p -- "$d/$(dirname -- "$f")"
    printf '%s\n' "$f" >"$d/$f"
  done
  git -C "$d" add -A
  git -C "$d" commit -qm files
  made_sandbox "$d"
  oshbx "$d" push
}

# Run oshbx in the background with default SIGINT handling, since non-interactive shells ignore SIGINT in bg jobs.
oshbx_background() {
  (cd -- "$1" && trap - INT && exec bash "$OSHBX") >"$2" 2>&1 &
}
# The jobs flag of bats starts its workers with SIGINT ignored, which no shell resets: a test sending INT skips there.
skip_if_int_ignored() { [[ "$(trap -p INT)" != *"''"* ]] || skip "bats --jobs ignores SIGINT: run without --jobs"; }

declared_store() {
  local store="$BATS_TEST_TMPDIR/store"
  git init -q -b main "$store"
  echo spec >"$store/s.md"
  git -C "$store" add s.md
  git -C "$store" commit -qm init
  write_plugin mine <<PLUGIN
mine_checkouts() { printf 'one\t%s\t/sandbox/mine-one\n' "$store"; }
PLUGIN
}
