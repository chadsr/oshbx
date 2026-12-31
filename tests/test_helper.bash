#!/usr/bin/env bash
export BATS_LIB_PATH="${BATS_LIB_PATH:-/usr/lib/bats}"
bats_load_library bats-support
bats_load_library bats-assert
bats_load_library bats-file

TESTS_DIR="$(cd -- "${BASH_SOURCE[0]%/*}" && pwd)"
ROOT="${TESTS_DIR%/*}"
OSHBX="$ROOT/oshbx"

# The same fallbacks as in the entry point, so that the suite runs wherever oshbx runs.
command -v sha256sum >/dev/null || sha256sum() { shasum -a 256 "$@"; }
# shellcheck disable=SC2120  # the helper calls it on standard input alone
command -v sha1sum >/dev/null || sha1sum() { shasum -a 1 "$@"; }
# The mode, the inode and the kind of a file. BSD stat takes -f where GNU stat takes -c.
file_mode() { stat -c %a -- "$@" 2>/dev/null || stat -f %Lp -- "$@"; }
file_inode() { stat -c %i -- "$@" 2>/dev/null || stat -f %i -- "$@"; }
file_kind() { { stat -c %F -- "$@" 2>/dev/null || stat -f %HT -- "$@"; } | tr '[:upper:]' '[:lower:]'; }
# Edit a file in place. BSD sed requires an extension after -i, so the backup is removed after.
sed_i() {
  local file="${*: -1}"
  sed -i.bak "$@" && rm -f -- "${file}.bak"
}

common_setup() {
  # Physical, like the paths oshbx prints.
  BATS_TEST_TMPDIR="$(cd -- "$BATS_TEST_TMPDIR" && pwd -P)"
  export HOME="$BATS_TEST_TMPDIR/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" TMPDIR="$BATS_TEST_TMPDIR/tmp" \
    XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/run" MOCK_SANDBOX_ID=11111111-2222-3333-4444-555555555555
  mkdir -p -- "$HOME" "$XDG_CONFIG_HOME" "$XDG_STATE_HOME" "$TMPDIR" "$XDG_RUNTIME_DIR"
  OSHBX_CFG="$XDG_CONFIG_HOME/oshbx"
  OSHBX_STATE_DIR="$XDG_STATE_HOME/oshbx-sync"
  export OSHBX_TEST_ROOT="$BATS_TEST_TMPDIR/sandbox" OSHBX_TEST_SBOX="$BATS_TEST_TMPDIR/sandboxes"
  mkdir -p -- "$OSHBX_TEST_ROOT" "$OSHBX_TEST_SBOX"
  export MOCK_LOG="$BATS_TEST_TMPDIR/calls.log"
  : >"$MOCK_LOG"
  export PATH="$TESTS_DIR/bin:$PATH"
  local mock
  # podman is the docker mock under a link with that name. It logs the name of each call.
  for mock in openshell docker podman pass openspec mise zstd tar; do
    [[ "$(command -v "$mock")" == "$TESTS_DIR/bin/$mock" ]] || fail "mock $mock is not first in PATH"
  done
  unset CLAUDE_CONFIG_DIR CODEX_HOME PASSWORD_STORE_DIR
  # Leave the directory of the repository, so that tools such as mise never pick up its config files.
  cd -- "$BATS_TEST_TMPDIR" || fail "cannot enter $BATS_TEST_TMPDIR"
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
  export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@test GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@test
}

# Put a basename first on PATH that prints the directory for dir/., as some coreutils do.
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

# A wc first on PATH that pads its counts, as BSD wc does.
wc_pads() {
  local real
  real="$(command -v wc)"
  mkdir -p -- "$BATS_TEST_TMPDIR/bin"
  {
    echo '#!/usr/bin/env bash'
    echo '"'"$real"'" "$@" | sed "s/^/       /"'
  } >"$BATS_TEST_TMPDIR/bin/wc"
  chmod +x "$BATS_TEST_TMPDIR/bin/wc"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

oshbx() { (cd -- "$1" && bash "$OSHBX" "${@:2}"); }
# The basename of $1, cleaned as oshbx does for the checkout, or 'repo' when nothing is left.
sb_base() {
  local base
  base="$(basename -- "$(real_path "$1")")"
  base="$(printf '%s' "$base" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9-' '-' | sed -E 's/^-+//; s/-+$//')"
  printf '%s\n' "${base:-repo}"
}
sb() { echo "$OSHBX_TEST_ROOT/$(sb_base "$1")"; }
# BSD readlink -f needs the last component to exist. The parent alone goes through it.
real_path() {
  [[ "$1" == /* ]] || set -- "$PWD/$1"
  echo "$(readlink -f -- "${1%/*}")/${1##*/}"
}
sb_name() {
  local top
  top="$(real_path "$1")"
  printf '%s-%s' "$(sb_base "$top" | cut -c1-12 | sed -E 's/-+$//')" "$(printf '%s' "$top" | sha1sum | cut -c1-6)"
}
made_sandbox() {
  local name
  name="$(sb_name "$1")"
  touch "$OSHBX_TEST_SBOX/$name"
  mkdir -p -- "$OSHBX_STATE_DIR"
  printf 'dir=%s\ntarget=/sandbox/%s\nbranch=\nhost_head=\nbase_tree=\n' "$(real_path "$1")" \
    "$(sb_base "$1")" >"$OSHBX_STATE_DIR/$name.env"
  printf 'oshbx-sync=/sandbox/%s\n' "$(sb_base "$1")" >"$OSHBX_TEST_SBOX/$name.annotations"
  printf '%s\n' "$MOCK_SANDBOX_ID" >"$OSHBX_TEST_SBOX/$name.id"
  # Do as the gateway, which keeps a directory per sandbox under $XDG_RUNTIME_DIR/os-s when it has one.
  [[ ! -d "$XDG_RUNTIME_DIR/os-s" ]] || mkdir -p -- "$XDG_RUNTIME_DIR/os-s/s/$MOCK_SANDBOX_ID"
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
# Create the repo $1 with the files $2.., in the object format $FORMAT when set, and push it to a mock sandbox.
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
  [[ "$kind" == plugin || "$kind" == base ]] || fail "use_bundled: plugin or base"
  mkdir -p -- "$OSHBX_CFG/${kind}s"
  cp -R -- "$ROOT/${kind}s/$name" "$OSHBX_CFG/${kind}s/$name"
  [[ "$kind" != plugin ]] || plugins_on "$name"
}
# Rewrite the plugins line of the config, sorted on one line as oshbx writes it. A fixture that isn't in it is off.
config_plugins() {
  local file="$OSHBX_CFG/config" name line
  local -a keep=() names=()
  local -A on=()
  [[ ! -f "$file" ]] || while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" == plugins=* ]]; then
      line="${line%%#*}"
      read -r -a names <<<"${line#plugins=}"
      for name in "${names[@]}"; do on["$name"]=1; done
    else
      keep+=("$line")
    fi
  done <"$file"
  for name in "$@"; do
    if [[ "$name" == -* ]]; then unset "on[${name#-}]"; else on["$name"]=1; fi
  done
  ((${#on[@]})) || [[ -f "$file" ]] || return 0
  mkdir -p -- "$OSHBX_CFG"
  mapfile -t names < <(printf '%s\n' "${!on[@]}" | LC_ALL=C sort)
  printf '%s\n' "${keep[@]}" "plugins=${names[*]-}" >"$file"
  # A plugin turned on here is trusted, as oshbx plugins enable does, with its drop-ins.
  for name in "${names[@]}"; do
    [[ -n "$name" ]] || continue
    [[ ! -d "$OSHBX_CFG/plugins/$name" ]] || trust "$name" || true
    trust_dropins "$name"
  done
}
# The drop-ins of the bundled plugin $1 while it is on, recorded as oshbx plugins enable NAME does.
trust_dropins() {
  local -a on=()
  [[ -d "$OSHBX_CFG/plugins/$1.d" && ! -d "$OSHBX_CFG/plugins/$1" && -f "$OSHBX_CFG/config" ]] || return 0
  read -r -a on <<<"$(sed -n 's/^plugins=\([^#]*\).*/\1/p' "$OSHBX_CFG/config")"
  [[ " ${on[*]-} " == *" $1 "* ]] || return 0
  trust "$1.d" || true
}
plugins_on() { config_plugins "$@"; }
plugins_off() { config_plugins "${@/#/-}"; }
# Record the trust in plugin $1 of the configuration folder, from its files as they are now. A fixture that changes
# such a plugin after it turns it on calls this again, as a user runs oshbx plugins enable again.
trust() {
  # shellcheck source=../lib/oshbx/plugin.sh
  (
    OSHBX_ROOT=$ROOT STATE_DIR=$OSHBX_STATE_DIR
    source "$ROOT/lib/oshbx/plugin.sh"
    trust_record "$1"
  )
}
# A plugin that the user wrote and that starts sessions. Its conf alone gives the command, the words after the name.
stub_harness() {
  local name="$1"
  shift
  ((${#})) || set -- "$name"
  mkdir -p -- "$OSHBX_CFG/plugins/$name"
  printf 'harness %s\n' "$*" >"$OSHBX_CFG/plugins/$name/plugin.conf"
  plugins_on "$name"
}
# A plugin that the user wrote, with the conf of stdin, on and trusted, as a turn-on without a question does.
conf_plugin() {
  write_conf "$1"
  plugins_on "$1"
}
# Write the conf of plugin $1 from stdin. The plugin stays off and untrusted.
write_conf() {
  mkdir -p -- "$OSHBX_CFG/plugins/$1"
  cat >"$OSHBX_CFG/plugins/$1/plugin.conf"
}
# The drop-in FILE of plugin NAME, from stdin. A plugin that is on keeps its trust.
write_drop_in() {
  mkdir -p -- "$OSHBX_CFG/plugins/$1.d"
  cat >"$OSHBX_CFG/plugins/$1.d/$2"
  [[ ! -f "$OSHBX_STATE_DIR/trust/$1" ]] || trust "$1" || true
  trust_dropins "$1"
}
# The archive of the directory $2 (mine's by default) for the project $1, where oshbx keeps what a plugin saves.
archive_of() { echo "$OSHBX_STATE_DIR/$(sb_name "$BATS_TEST_TMPDIR/$1").state${2:-/sandbox/.local/share/mine}.tzst"; }
# The content of the member $2 of the archive $1. Its members are under the directory that the archive is named after.
saved() {
  local base=${1##*/}
  tar -xOf "$1" "${base%%.*}/$2"
}
# A saved copy of the directory $2 for the project $1, with the file $3 that holds $4, as a pull leaves it.
saved_state() {
  local dir
  dir="$OSHBX_STATE_DIR/$(sb_name "$BATS_TEST_TMPDIR/$1").state${2:-/sandbox/.local/share/mine}"
  mkdir -p -- "${dir%/*}/stage/${dir##*/}"
  printf '%s\n' "${4:-a session}" >"${dir%/*}/stage/${dir##*/}/${3:-notes}"
  # A plain tar, which the mock zstd of the sandbox hands on as it is.
  tar -C "${dir%/*}/stage" -cf "$dir.tzst" "${dir##*/}"
  rm -rf -- "${dir%/*}/stage"
  printf 'x\n' >"$dir.hash"
}
# A link in plugins/ to TARGET: the user makes links, and oshbx leaves them.
link_plugin() {
  mkdir -p -- "$OSHBX_CFG/plugins"
  ln -s -- "$2" "$OSHBX_CFG/plugins/$1"
}
# shellcheck disable=SC2034  # the tests read it
# The bundled provider plugins, by name: another plugin can hold a profile.yaml next to a layer. Rows hold
# name|variable|auth_style|header|host|path|binaries, and the path is empty where the host serves that API alone.
PROVIDER_PLUGINS=(
  'anthropic|ANTHROPIC_API_KEY|header|x-api-key|api.anthropic.com||/usr/local/bin/claude, /usr/local/bin/opencode'
  'zai-coding-plan|ZAI_CODING_PLAN_API_KEY|bearer|authorization|api.z.ai||/usr/local/bin/opencode'
  'openai|OPENAI_API_KEY|bearer|authorization|api.openai.com||/usr/local/bin/opencode, /usr/local/lib/codex/bin/codex'
  'opencode-console|OPENCODE_API_KEY|bearer|authorization|opencode.ai|/inference/**|/usr/local/bin/opencode'
  'ollama-cloud|OLLAMA_API_KEY|bearer|authorization|ollama.com|/v1/**|/usr/local/bin/opencode'
  'zai|ZAI_API_KEY|bearer|authorization|api.z.ai|/api/paas/v4/**|/usr/local/bin/opencode'
)
write_plugin() {
  mkdir -p -- "$OSHBX_CFG/plugins/$1"
  cat >"$OSHBX_CFG/plugins/$1/plugin.sh"
  plugins_on "$1"
}
harness_binary() {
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
# Leave a Unix socket file at $1: git's own daemon makes it when it's killed before it can clean up.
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
  stub_harness a
  use_bundled base alpine
  use_bundled plugin docker
}
# A project with profile one, whose credential A_KEY mine gives from the file $KEY. $1: `required:`.
credentialed() {
  local vars="A_KEY" required="${1:-true}"
  configured proj
  {
    echo 'id: one'
    echo 'credentials:'
    echo '  - name: api_key'
    printf '    env_vars: [%s]\n' "${vars// /, }"
    echo "    required: ${required}"
  } >"$XDG_CONFIG_HOME/openshell/profiles/one.yaml"
  sha256sum "$XDG_CONFIG_HOME"/openshell/profiles/*.yaml >"$OSHBX_STATE_DIR/profiles.sha256"
  export KEY="$BATS_TEST_TMPDIR/key"
  printf 'old\n' >"$KEY"
  write_plugin mine <<'PLUGIN'
mine_credential() { cat "$KEY"; }
PLUGIN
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

assert_not_called() {
  run grep "^$1" "$MOCK_LOG"
  assert_failure
}
# The checks of the image ran in one container of the final image, after the build. A hook can run a check of its own.
checked_image() {
  local tool calls
  calls="$(grep '^docker run --rm --network none oshbx-sandbox sh -c ' "$MOCK_LOG" || true)"
  [[ "$(grep -c '^docker run --rm --network none oshbx-sandbox sh -c ' "$MOCK_LOG")" == 1 ]] ||
    fail "the checks of the image are not one call: ${calls:-none}"
  awk '/^docker build .* -t oshbx-sandbox /{b = 1}
    /^docker run --rm --network none oshbx-sandbox sh -c /{exit !b}' "$MOCK_LOG" ||
    fail "the checks of the image ran before the build"
  for tool in "$@"; do
    [[ "$calls" == *"$tool --version"* ]] || fail "${tool} --version is not among the checks of the image"
  done
}
forget_calls() { : >"$MOCK_LOG"; }

# Make OpenShell list the sandbox of $1 alone. Its annotation is repository $2, and its phase is $3.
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

# The factories below write a git or cp shim and print its directory for PATH.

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

# bash cannot reset SIGINT it inherited as ignored, as in a parallel bats test: perl can.
exec_int_default() { exec perl -e '$SIG{INT} = "DEFAULT"; exec @ARGV' -- "$@"; }

# Run oshbx in the background with SIGINT reset: non-interactive shells ignore it in background jobs.
oshbx_background() {
  (cd -- "$1" && exec_int_default bash "$OSHBX") >"$2" 2>&1 &
}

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

# A tar first on PATH that fails when it packs, with what tar says: the sandbox has no working tar.
tar_fails_pack() {
  local bin="$BATS_TEST_TMPDIR/bin" real
  mkdir -p -- "$bin"
  real="$(command -v tar)"
  # shellcheck disable=SC2016  # the stub runs this
  printf '#!/usr/bin/env bash\n' >"$bin/tar"
  # shellcheck disable=SC2016  # the stub runs this
  printf '[[ "$3" != -cf || "$5" != -- ]] || { echo "tar: cannot pack" >&2; exit 2; }\n' >>"$bin/tar"
  # shellcheck disable=SC2016  # the stub runs this
  printf 'exec "%s" "$@"\n' "$real" >>"$bin/tar"
  chmod +x "$bin/tar"
  export PATH="$bin:$PATH"
}
# A zstd first on PATH that fails when it packs, with what zstd says: the sandbox has no working zstd.
zstd_fails_pack() {
  local bin="$BATS_TEST_TMPDIR/bin" real
  mkdir -p -- "$bin"
  real="$(command -v zstd)"
  # shellcheck disable=SC2016  # the stub runs this
  printf '#!/usr/bin/env bash\n' >"$bin/zstd"
  # shellcheck disable=SC2016  # the stub runs this
  printf '[[ "$1" != -T0 ]] || { echo "zstd: cannot pack" >&2; exit 2; }\n' >>"$bin/zstd"
  # shellcheck disable=SC2016  # the stub runs this
  printf 'exec "%s" "$@"\n' "$real" >>"$bin/zstd"
  chmod +x "$bin/zstd"
  export PATH="$bin:$PATH"
}
