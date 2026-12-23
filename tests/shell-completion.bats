#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
# shellcheck disable=SC2153  # ROOT and OSHBX_CFG come from test_helper.bash, which bats loads

# shellcheck source=../completions/oshbx.bash
source "$ROOT/completions/oshbx.bash"
# The completions find the bundled plugins beside oshbx on PATH. The helper's oshbx function would hide it.
setup() {
  common_setup
  unset -f oshbx
  export PATH="$ROOT:$PATH"
}

commands() { sed -n 's/^COMMANDS="\(.*\)"$/\1/p' "$OSHBX"; }
# The word and its help text go on a line each, under the names the zsh or fish script uses.
zsh_texts() { sed -n "s/^    '\([a-z-]*\):\(.*\)'$/\1\t\2/p" "$ROOT/completions/_oshbx"; }
# A printf format holds a % or a backslash, and no text of a word.
fish_texts() {
  sed -n "/^function __fish_oshbx_[a-z_]*\$/,/^end/{
    s/^[[:space:]]*\([a-z-]*\) '\([^'%\\\\]*\)'.*/\1\t\2/p
    s/^[[:space:]]*printf '%s\\\\t%s\\\\n' \([a-z-]*\) '\([^'%\\\\]*\)'.*/\1\t\2/p
  }" "$ROOT/completions/oshbx.fish"
}
# Every plugin the scripts can offer: the bundled ones and those of the configuration folder.
# shellcheck disable=SC2153  # OSHBX_CFG comes from test_helper.bash, which bats loads
all_plugins() {
  local d
  for d in "$ROOT/plugins"/* "$OSHBX_CFG/plugins"/*; do
    [[ -d "$d" && "${d##*/}" =~ ^[a-z][a-z0-9-]*$ ]] || continue
    printf '%s\n' "${d##*/}"
  done | LC_ALL=C sort -u
}

# What completes the last word of oshbx $1, sorted.
completed() {
  local -a words
  read -r -a words <<<"$1"
  COMP_WORDS=(oshbx "${words[@]}")
  [[ -n "$1" && "$1" != *" " ]] || COMP_WORDS+=("")
  COMP_CWORD=$((${#COMP_WORDS[@]} - 1))
  COMPREPLY=()
  _oshbx 2>/dev/null
  ((${#COMPREPLY[@]})) || return 0
  printf '%s\n' "${COMPREPLY[@]}" | LC_ALL=C sort
}

# The last word of oshbx $2 offers the words from $3 on, as function $1 finds them.
assert_offers_by() {
  run "$1" "$2"
  assert_success
  assert_output "$(printf '%s\n' "${@:3}" | LC_ALL=C sort)"
}

assert_offers() { assert_offers_by completed "$@"; }

# What zsh offers the last word of oshbx $1, sorted. Needs zsh.
zsh_completed() {
  local -a words
  read -r -a words <<<"$1"
  [[ -n "$1" && "$1" != *" " ]] || words+=("")
  zsh -f -s "$ROOT/completions/_oshbx" "${words[@]}" 2>/dev/null <<'ZSH' | LC_ALL=C sort
    compdef() { :; }
    compadd() {
      local -a a
      [[ $1 == -- ]] && shift
      if [[ $1 == -a ]]; then a=("${(@P)2}"); else a=("$@"); fi
      ((${#a})) && print -l -- $a
    }
    _describe() { local -a d; d=("${(@P)2}"); ((${#d})) && print -l -- ${d%%:*}; }
    _directories() { print -r -- directories; }
    _files() { print -r -- files; }
    source "$1" >/dev/null
    shift
    words=(oshbx "$@")
    CURRENT=${#words}
    _oshbx
ZSH
}

# The same, with the text zsh shows beside each word of a _describe, as word<TAB>text. Needs zsh.
zsh_described() {
  local -a words
  read -r -a words <<<"$1"
  [[ -n "$1" && "$1" != *" " ]] || words+=("")
  zsh -f -s "$ROOT/completions/_oshbx" "${words[@]}" 2>/dev/null <<'ZSH' | LC_ALL=C sort
    compdef() { :; }
    compadd() { :; }
    _describe() { local -a d; d=("${(@P)2}"); ((${#d})) && print -l -- $d; }
    _directories() { :; }
    _files() { :; }
    source "$1" >/dev/null
    shift
    words=(oshbx "$@")
    CURRENT=${#words}
    _oshbx
ZSH
}

# What fish offers the last word of oshbx $1, sorted. Needs fish.
fish_completed() {
  fish -c "source '$ROOT/completions/oshbx.fish'; complete -C 'oshbx $1'" </dev/null 2>/dev/null | cut -f1 | LC_ALL=C sort
}

# The same without the options, which depend on the version of fish.
fish_words() { fish_completed "$1" | grep -v -- '^-' || true; }

# The word and its help text on a line each, as fish shows them for oshbx $1. Needs fish.
fish_shows_texts() {
  fish -c "source '$ROOT/completions/oshbx.fish'; complete -C 'oshbx $1'" </dev/null 2>/dev/null |
    awk -F '\t' 'NF == 2 && $2 != "Directory"' | LC_ALL=C sort
}

# The plugins of $2 are offered for the line $1, and none of those in $3 (both blank-separated lists).
assert_plugin_names() {
  local line=$1 want=$2 not=$3 got
  got="$("$4" "$line")"
  for p in $want; do
    grep -qx -- "$p" <<<"$got" || fail "after '${line}' the completion doesn't offer ${p}: ${got//$'\n'/ }"
  done
  for p in $not; do
    ! grep -qx -- "$p" <<<"$got" || fail "after '${line}' the completion offers ${p}, which is on, or which is no plugin"
  done
  # Nothing else: every other word is a plugin, or the yes option of enable.
  while read -r p; do
    [[ "$p" == --yes || "$(all_plugins)" == *"$p"* ]] || fail "after '${line}' the completion offers ${p}, which is no plugin"
  done <<<"$got"
}

workdir() {
  local d="$BATS_TEST_TMPDIR/work"
  mkdir -p "$d/in/three" "$d/one" "$d/two" "$HOME/one" "$HOME/two"
  : >"$d/in/plain"
  : >"$HOME/plain"
  cd -- "$d/in"
}

assert_directories() {
  echo "oshbx $1<TAB>" # printed on failure
  assert_offers "$1 " three
  assert_offers "$1 ../" ../in ../one ../two
  # shellcheck disable=SC2088  # literal: what the script must offer
  assert_offers "$1 ~/" '~/one' '~/two'
}

@test "shell-completion: The words offered (The first word in bash): every command, the harnesses, -v, --version, --with, -w and the directories, and nothing else" {
  local -a cmds
  workdir
  stub_harness claude
  stub_harness opencode
  read -r -a cmds <<<"$(commands)"
  assert_offers "" "${cmds[@]}" claude opencode -v --version -w --with three
  assert_offers o opencode
  assert_offers - -v --version -w --with
}

@test "shell-completion: Completion scripts (A harness the user wrote): a plugin written in the plugins folder is offered as the first word once it's turned on" {
  local -a cmds
  workdir
  read -r -a cmds <<<"$(commands)"
  mkdir -p -- "$OSHBX_CFG/plugins/codex"
  cat >"$OSHBX_CFG/plugins/codex/plugin.sh" <<'PLUGIN'
codex_session_pre() { :; }
PLUGIN
  printf 'harness codex --sandbox\n' >"$OSHBX_CFG/plugins/codex/plugin.conf"
  assert_offers "" "${cmds[@]}" -v --version -w --with three
  plugins_on codex
  assert_offers "" "${cmds[@]}" codex -v --version -w --with three
}

@test "shell-completion: Completion scripts (A bundled harness): the bundled claude is offered when it's on and the folder has no entry called claude" {
  local -a cmds
  workdir
  read -r -a cmds <<<"$(commands)"
  plugins_on claude
  assert_not_exists "$OSHBX_CFG/plugins"
  assert_offers "" "${cmds[@]}" claude -v --version -w --with three
  assert_directories claude
}

@test "shell-completion: The words offered (The word after pull): --force and the directories, and nothing else" {
  workdir
  assert_offers "pull " --force three
  assert_offers "pull --" --force
  assert_offers "pull t" three
}

@test "shell-completion: The words offered (The word after push): --with, -w and the directories, and nothing else" {
  workdir
  assert_offers "push " --with -w three
  assert_offers "push --" --with
  assert_offers "push --w" --with
  assert_offers "push -w" -w
  assert_offers "push -" --with -w
  assert_offers "push t" three
  # shellcheck disable=SC2088  # literal: what the script must offer
  assert_offers "push ~/." '~/.' '~/..' '~/.config' '~/.local'
}

@test "shell-completion: The words offered (The value of with): the script offers no word and leaves the files to the shell" {
  workdir
  # In place of readline, this keeps what the script asks of the shell.
  compopt() { printf '%s\n' "$*" >>"$BATS_TEST_TMPDIR/compopt"; }
  assert_offers "push --with "
  assert_offers "push -w e"
  assert_offers "--with "
  assert_offers "--with .env --with "
  run cat "$BATS_TEST_TMPDIR/compopt"
  assert_success
  assert_line -n 0 '-o filenames'
  assert_line -n 1 '-o default'
  # The same as text with no zsh or fish on the host.
  run grep -F -c '{ _files; return }' "$ROOT/completions/_oshbx"
  assert_success
  assert_output 1
  run grep -F -c -- "-n '__fish_oshbx_with_value' -a '(__fish_complete_path (commandline -ct))'" \
    "$ROOT/completions/oshbx.fish"
  assert_success
  assert_output 1
  run grep -F -c 'function __fish_oshbx_with_value' "$ROOT/completions/oshbx.fish"
  assert_success
  assert_output 1
}

@test "shell-completion: The words offered (After a value of with): --with, -w and the directories again, and, at the start of a session, the harnesses" {
  workdir
  stub_harness claude
  assert_offers "--with .env " --with -w claude three
  assert_offers "-w a --with b " --with -w claude three
  assert_offers "push --with .env " --with -w three
  assert_offers "push -w a -w b " --with -w three
  # A pair doesn't change the position: the word after it completes as if the pair weren't typed.
  assert_offers "--with .env claude " three
  assert_offers "push --with .env three "
  assert_offers "push --with .env ../" ../in ../one ../two
}

@test "shell-completion: The words offered (A directory word): after stop, rebuild, discard --state, a harness or pull --force, the directories alone" {
  workdir
  stub_harness claude
  local cmd
  for cmd in stop rebuild discard 'pull --force' 'discard --state' claude; do
    if [[ "$cmd" == discard ]]; then continue; fi
    assert_directories "$cmd"
  done
}

@test "shell-completion: The words offered (The word after prune): --state alone" {
  workdir
  assert_offers "prune " --state
  assert_offers "prune --" --state
}

@test "shell-completion: The words offered (The word after discard): --state and the directories, and nothing else" {
  workdir
  assert_offers "discard " --state three
  assert_offers "discard --" --state
  assert_offers "discard t" three
  assert_offers "discard --s" --state
}

@test "shell-completion: The words offered (A word that takes none): nothing after setup, ls, halt, diagnose, help, -v, --version, prune --state or completion bash, after a name of plugins GROUP default, or once a command has its directory" {
  workdir
  stub_harness claude
  local line
  # The state flag of discard leaves the directory word.
  for line in 'setup ' 'ls ' 'halt ' 'diagnose ' 'help ' '-v ' '--version ' 'prune --state ' 'completion bash ' \
    'plugins harness default opencode ' 'plugins credential default pass ' 'push three ' 'pull --force three ' \
    'discard --state three ' 'claude three ' 'three '; do
    assert_offers "$line"
  done
}

@test "shell-completion: The words offered (The word after completion): bash, zsh and fish, and nothing else" {
  local file
  assert_offers "completion " bash fish zsh
  assert_offers "completion b" bash
  for file in oshbx.bash _oshbx oshbx.fish; do
    run grep -c 'bash zsh fish' "$ROOT/completions/$file"
    assert_success
  done
}

@test "shell-completion: The words offered (The word after plugins): enable, disable, wants, harness and credential, and nothing else" {
  assert_offers "plugins " credential disable enable harness wants
  assert_offers "plugins e" enable
  assert_offers "plugins h" harness
  assert_offers "plugins c" credential
  assert_offers "plugins w" wants
  # The same as text with no zsh or fish on the host.
  run grep -c -F "plugins) _describe 'command' subcmds" "$ROOT/completions/_oshbx"
  assert_success
  assert_output 1
  run grep -c -F -- "-n '__fish_oshbx_before plugins' -a '(__fish_oshbx_plugins_words)'" "$ROOT/completions/oshbx.fish"
  assert_success
  assert_output 1
}

@test "shell-completion: The words offered (The word after a group): default alone, and nothing else" {
  assert_offers "plugins harness " default
  assert_offers "plugins credential " default
  assert_offers "plugins harness d" default
}

@test "shell-completion: The words offered (The plugins that are off): after plugins enable, the plugins that are off and --yes at the first place alone" {
  stub_harness claude
  stub_harness opencode
  assert_plugin_names 'plugins enable ' $'codex\ndocker\nmise\n--yes' 'claude opencode' completed
  assert_offers "plugins enable -" --yes
  assert_offers "plugins enable --y" --yes
  assert_offers "plugins enable c" codex
  # After a name, the plugins still to name, without the yes option.
  assert_plugin_names 'plugins enable codex ' $'docker\nmise' 'claude opencode codex --yes' completed
  assert_plugin_names 'plugins enable --yes ' 'codex docker mise' 'claude opencode --yes' completed
}

@test "shell-completion: The words offered (The plugins that are on): after plugins disable, the plugins that are on, and nothing else" {
  stub_harness claude
  stub_harness opencode
  assert_plugin_names 'plugins disable ' 'claude opencode' 'codex docker --yes' completed
  assert_offers "plugins disable c" claude
  assert_plugin_names 'plugins disable claude ' 'opencode' 'codex claude --yes' completed
}

@test "shell-completion: The words offered (The plugins for wants): after plugins wants, every plugin, on or off, and nothing else" {
  stub_harness claude
  assert_plugin_names 'plugins wants ' $'claude\ndocker\nmise' '--yes' completed
  assert_plugin_names 'plugins wants claude ' 'codex mise' 'claude --yes' completed
  assert_offers "plugins wants m" mise
}

@test "shell-completion: The words offered (The harnesses that are on): after plugins harness default, the harnesses that start sessions, on or off, and nothing else" {
  stub_harness claude
  stub_harness opencode
  write_plugin pass <<'PLUGIN'
pass_credential() { :; }
PLUGIN
  write_plugin docker <<'PLUGIN'
docker_image_built() { :; }
PLUGIN
  assert_offers "plugins harness default " claude codex opencode
  assert_offers "plugins harness default c" claude codex
  stub_harness codex mine
  assert_offers "plugins harness default " claude codex opencode
}

@test "shell-completion: The words offered (The credential plugins that are on): after plugins credential default, the credential plugins, on or off, and nothing else" {
  stub_harness claude
  write_plugin pass <<'PLUGIN'
pass_credential() { :; }
PLUGIN
  write_plugin keychain-macos <<'PLUGIN'
keychain_macos_credential() { :; }
PLUGIN
  write_plugin docker <<'PLUGIN'
docker_image_built() { :; }
PLUGIN
  assert_offers "plugins credential default " keychain-macos pass secret-service-linux
  assert_offers "plugins credential default p" pass
  write_plugin vault <<'PLUGIN'
function vault_credential() { :; }
PLUGIN
  assert_offers "plugins credential default v" vault
}

@test "shell-completion: The help text of the commands (The same texts): each word has the same text in the script of zsh and in that of fish, and the script of bash holds none" {
  local word text
  assert_equal "$(zsh_texts | LC_ALL=C sort)" "$(fish_texts | LC_ALL=C sort)"
  while IFS=$'\t' read -r word text; do
    run grep -cF -- "$text" "$ROOT/completions/oshbx.bash"
    assert_failure
  done < <(zsh_texts)
}

@test "shell-completion: The help text of the commands (The first word in zsh and fish): every command has its help text, the one of plugins and the one of discard say what they do" {
  local -a cmds
  read -r -a cmds <<<"$(commands)"
  assert_equal '' "$(zsh_texts | head -n "${#cmds[@]}" | grep -v $'\t.')"
  assert_equal '' "$(fish_texts | head -n "${#cmds[@]}" | grep -v $'\t.')"
  run zsh_texts
  assert_line $'plugins\tlist, enable and disable the plugins'
  assert_line $'discard\tforget the sandbox, keeping its tree under a git ref'
  run fish_texts
  assert_line $'plugins\tlist, enable and disable the plugins'
  assert_line $'discard\tforget the sandbox, keeping its tree under a git ref'
}

@test "shell-completion: The help text of the commands (The word after plugins in zsh and fish): enable says it turns plugins on, disable off, wants what it shows, and harness and credential list the group" {
  run zsh_texts
  assert_line $'enable\tturn plugins on'
  assert_line $'disable\tturn plugins off'
  assert_line $'wants\tshow what a plugin asks for'
  assert_line $'harness\tlist the harnesses'
  assert_line $'credential\tlist the credential plugins'
  run fish_texts
  assert_line $'enable\tturn plugins on'
  assert_line $'disable\tturn plugins off'
  assert_line $'wants\tshow what a plugin asks for'
  assert_line $'harness\tlist the harnesses'
  assert_line $'credential\tlist the credential plugins'
}

@test "shell-completion: The help text of the commands (The word after a group in zsh and fish): default says which default it sets" {
  run zsh_texts
  assert_line $'default\tset the default harness'
  assert_line $'default\tset the default credential plugin'
  run fish_texts
  assert_line $'default\tset the default harness'
  assert_line $'default\tset the default credential plugin'
}

@test "shell-completion: The help text of the commands (The state option in zsh and fish): --state says that what was saved goes too" {
  run zsh_texts
  assert_line $'--state\twhat was saved goes too'
  run fish_texts
  assert_line $'--state\twhat was saved goes too'
}

@test "shell-completion: The commands and the options in the completion (The commands and the options in the completion): each of the three scripts names every command, --force, --state, --yes, --with, -w, -v and --version" {
  local file word got
  local -a cmds opts
  read -r -a cmds <<<"$(commands)"
  ((${#cmds[@]} > 1)) || fail "COMMANDS was not read from the entry point"
  for file in oshbx.bash _oshbx oshbx.fish; do
    # A dropped command shows when the order matches the entry point.
    case $file in
    oshbx.bash) got="$(sed -n 's/^  local cmds="\(.*\)"$/\1/p' "$ROOT/completions/$file")" ;;
    _oshbx) got="$(zsh_texts | head -n "${#cmds[@]}" | cut -f1 | paste -sd' ' -)" ;;
    oshbx.fish) got="$(fish_texts | head -n "${#cmds[@]}" | cut -f1 | paste -sd' ' -)" ;;
    esac
    assert_equal "${cmds[*]}" "$got"
    # How each script offers its force, state, yes, with and version flags, and -v.
    case $file in
    oshbx.bash) opts=('--force)' '--state)' '--yes' '-v --version' '--with -w') ;;
    _oshbx) opts=('-- --force' '--state:' '-- --yes' '-v --version' '-- --with') ;;
    oshbx.fish) opts=('-l force' '__fish_oshbx_state)' '-- --yes' '-s v -l version' '-s w -l with') ;;
    esac
    for word in "${opts[@]}"; do
      run grep -cF -- "$word" "$ROOT/completions/$file"
      assert_success
    done
  done
}

@test "shell-completion: Completion scripts (A harness turned on later): a harness turned on after the shell has loaded the script is offered" {
  local -a cmds
  workdir
  stub_harness claude
  read -r -a cmds <<<"$(commands)"
  assert_offers "" "${cmds[@]}" claude -v --version -w --with three
  stub_harness codex
  assert_offers "" "${cmds[@]}" claude codex -v --version -w --with three
  assert_directories codex
}

@test "shell-completion: The words offered (A harness with its description), in zsh: the first word comes with the description line of its plugin.conf" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  stub_harness opencode mine
  printf 'description A session of my own agent\n' >>"$OSHBX_CFG/plugins/opencode/plugin.conf"
  trust opencode
  run zsh_described ""
  assert_success
  assert_line 'opencode:A session of my own agent'
  assert_line 'push:push the working tree into the sandbox'
}

@test "shell-completion: Completion scripts (A harness the user wrote), in zsh: a plugin written in the plugins folder is offered as the first word once it's turned on" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  local -a cmds
  read -r -a cmds <<<"$(commands)"
  mkdir -p -- "$OSHBX_CFG/plugins/codex"
  printf 'harness codex --sandbox\n' >"$OSHBX_CFG/plugins/codex/plugin.conf"
  assert_offers_by zsh_completed "" "${cmds[@]}" -v --version --with -w directories
  plugins_on codex
  assert_offers_by zsh_completed "" "${cmds[@]}" codex -v --version --with -w directories
}

@test "shell-completion: Completion scripts (A harness turned on later), in zsh: a harness turned on after the shell has loaded the script is offered" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  local -a cmds
  stub_harness claude
  read -r -a cmds <<<"$(commands)"
  assert_offers_by zsh_completed "" "${cmds[@]}" claude -v --version --with -w directories
  stub_harness codex
  assert_offers_by zsh_completed "" "${cmds[@]}" claude codex -v --version --with -w directories
  assert_offers_by zsh_completed "codex " directories
}

@test "shell-completion: Completion scripts (A bundled harness), in zsh: the bundled claude is offered when it's on and the folder has no entry called claude" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  local -a cmds
  read -r -a cmds <<<"$(commands)"
  plugins_on claude
  assert_not_exists "$OSHBX_CFG/plugins"
  assert_offers_by zsh_completed "" "${cmds[@]}" claude -v --version --with -w directories
}

@test "shell-completion: Completion scripts (A harness the user wrote), in fish: a plugin written in the plugins folder is offered as the first word once it's turned on" {
  command -v fish >/dev/null || skip "fish is not installed"
  local -a cmds
  workdir
  read -r -a cmds <<<"$(commands)"
  mkdir -p -- "$OSHBX_CFG/plugins/codex"
  printf 'harness codex --sandbox\n' >"$OSHBX_CFG/plugins/codex/plugin.conf"
  assert_offers_by fish_words "" "${cmds[@]}" three/
  plugins_on codex
  assert_offers_by fish_words "" "${cmds[@]}" codex three/
}

@test "shell-completion: Completion scripts (A harness turned on later), in fish: a harness turned on after the shell has loaded the script is offered" {
  command -v fish >/dev/null || skip "fish is not installed"
  local -a cmds
  workdir
  stub_harness claude
  read -r -a cmds <<<"$(commands)"
  assert_offers_by fish_words "" "${cmds[@]}" claude three/
  stub_harness codex
  assert_offers_by fish_words "" "${cmds[@]}" claude codex three/
  assert_offers_by fish_words "codex " three/
}

@test "shell-completion: Completion scripts (A bundled harness), in fish: the bundled claude is offered when it's on and the folder has no entry called claude" {
  command -v fish >/dev/null || skip "fish is not installed"
  local -a cmds
  workdir
  read -r -a cmds <<<"$(commands)"
  plugins_on claude
  assert_not_exists "$OSHBX_CFG/plugins"
  assert_offers_by fish_words "" "${cmds[@]}" claude three/
  assert_offers_by fish_words "claude " three/
}

@test "shell-completion: The words offered (A harness with its description), in fish: the first word comes with the description line of its plugin.conf" {
  command -v fish >/dev/null || skip "fish is not installed"
  stub_harness opencode mine
  printf 'description A session of my own agent\n' >>"$OSHBX_CFG/plugins/opencode/plugin.conf"
  trust opencode
  run fish -c "source '$ROOT/completions/oshbx.fish'; complete -C 'oshbx opencode'" </dev/null 2>/dev/null
  assert_success
  assert_output --partial $'opencode\tA session of my own agent'
}

@test "shell-completion: The words offered (The first word), in zsh: every command, the harnesses, the options and the directories" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  local -a cmds
  stub_harness claude
  read -r -a cmds <<<"$(commands)"
  assert_offers_by zsh_completed "" "${cmds[@]}" claude -v --version --with -w directories
}

@test "shell-completion: The words offered (The word after each command), in zsh: the words of bash, and nothing after a name" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  local line
  stub_harness claude
  assert_offers_by zsh_completed "plugins " credential disable enable harness wants
  assert_offers_by zsh_completed "plugins harness " default
  assert_offers_by zsh_completed "pull " --force directories
  assert_offers_by zsh_completed "pull --force " directories
  assert_offers_by zsh_completed "prune " --state
  assert_offers_by zsh_completed "discard " --state directories
  assert_offers_by zsh_completed "discard --state " directories
  assert_offers_by zsh_completed "push " --with -w directories
  assert_offers_by zsh_completed "stop " directories
  assert_offers_by zsh_completed "claude " directories
  for line in 'prune --state ' setup ls halt diagnose help --version; do assert_offers_by zsh_completed "$line "; done
}

@test "shell-completion: The words offered (The names after plugins), in zsh: --yes and the plugins that are off after enable, those that are on after disable, every plugin after wants" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  stub_harness claude
  stub_harness opencode
  assert_plugin_names 'plugins enable ' $'codex\ndocker\nmise\n--yes' 'claude opencode' zsh_completed
  assert_plugin_names 'plugins enable codex ' 'docker mise' 'claude opencode codex --yes' zsh_completed
  assert_plugin_names 'plugins enable --yes ' 'codex docker mise' 'claude opencode --yes' zsh_completed
  assert_plugin_names 'plugins disable ' 'claude opencode' 'codex docker --yes' zsh_completed
  assert_plugin_names 'plugins disable claude ' 'opencode' 'codex claude --yes' zsh_completed
  assert_plugin_names 'plugins wants ' 'claude codex mise' '--yes' zsh_completed
}

@test "shell-completion: The words offered (The value of with), in zsh: the shell completes the value" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  assert_offers_by zsh_completed "--with " files
  assert_offers_by zsh_completed "-w e" files
}

@test "shell-completion: The words offered (After a value of with), in zsh: the pairs go, and the harnesses and the options come back" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  stub_harness claude
  assert_offers_by zsh_completed "--with .env " claude --with -w directories
  assert_offers_by zsh_completed "-w a --with b " claude --with -w directories
  assert_offers_by zsh_completed "push --with .env " --with -w directories
  assert_offers_by zsh_completed "push -w a -w b " --with -w directories
  assert_offers_by zsh_completed "--with .env claude " directories
}

@test "shell-completion: The words offered (The first word), in fish: every command and the harnesses, and the commands that match a prefix" {
  command -v fish >/dev/null || skip "fish is not installed"
  local -a cmds
  workdir
  stub_harness claude
  stub_harness opencode
  read -r -a cmds <<<"$(commands)"
  assert_offers_by fish_words "" "${cmds[@]}" claude opencode three/
  assert_offers_by fish_words p plugins prune pull push
}

@test "shell-completion: The words offered (The word after each command), in fish: the words of bash, and nothing after a name" {
  command -v fish >/dev/null || skip "fish is not installed"
  local line
  workdir
  stub_harness claude
  assert_offers_by fish_words "plugins " credential disable enable harness wants
  assert_offers_by fish_words "plugins e" enable
  assert_offers_by fish_words "plugins w" wants
  assert_offers_by fish_words "plugins harness " default
  assert_offers_by fish_words "completion " bash fish zsh
  assert_offers_by fish_words "pull " three/
  assert_offers_by fish_words "pull --force " three/
  assert_offers_by fish_words "push " three/
  assert_offers_by fish_words "stop " three/
  assert_offers_by fish_words "discard " three/
  assert_offers_by fish_words "discard --state " three/
  assert_offers_by fish_words "claude " three/
  for line in 'prune --state ' setup ls halt diagnose help --version; do assert_offers_by fish_words "$line "; done
}

@test "shell-completion: The words offered (The names after plugins), in fish: --yes and the plugins that are off after enable, those that are on after disable, every plugin after wants" {
  command -v fish >/dev/null || skip "fish is not installed"
  stub_harness claude
  stub_harness opencode
  assert_plugin_names 'plugins enable ' $'codex\ndocker\nmise\n--yes' 'claude opencode' fish_completed
  assert_plugin_names 'plugins enable codex ' 'docker mise' 'claude opencode codex --yes' fish_completed
  assert_plugin_names 'plugins enable --yes ' 'codex docker mise' 'claude opencode --yes' fish_completed
  assert_plugin_names 'plugins disable ' 'claude opencode' 'codex docker --yes' fish_completed
  assert_plugin_names 'plugins disable claude ' 'opencode' 'codex claude --yes' fish_completed
  assert_plugin_names 'plugins wants ' 'claude codex mise' '--yes' fish_completed
}

@test "shell-completion: The words offered (The options), in fish: a dash brings the options of the place" {
  command -v fish >/dev/null || skip "fish is not installed"
  workdir
  assert_offers_by fish_completed "-" -v --version --with -w
  assert_offers_by fish_completed "pull -" --force
  assert_offers_by fish_completed "prune -" --state
  assert_offers_by fish_completed "discard -" --state
  assert_offers_by fish_completed "push -" --with -w
}

@test "shell-completion: The words offered (The value of with), in fish: the shell completes the value" {
  command -v fish >/dev/null || skip "fish is not installed"
  workdir
  assert_offers_by fish_completed "--with " plain three/
}

@test "shell-completion: The words offered (After a value of with), in fish: the pairs go, and the harnesses and the directories come back" {
  command -v fish >/dev/null || skip "fish is not installed"
  workdir
  stub_harness claude
  assert_offers_by fish_words "--with .env " claude three/
  assert_offers_by fish_words "-w a --with b " claude three/
  assert_offers_by fish_words "push --with .env " three/
  assert_offers_by fish_words "push -w a -w b " three/
  assert_offers_by fish_words "--with .env claude " three/
}

@test "shell-completion: The help text of the commands (The same texts), in fish: fish shows beside each word the text of the script of zsh" {
  command -v fish >/dev/null || skip "fish is not installed"
  local -a cmds
  read -r -a cmds <<<"$(commands)"
  assert_equal "$(zsh_texts | head -n "${#cmds[@]}" | LC_ALL=C sort)" "$(fish_shows_texts "")"
  assert_equal "$(zsh_texts | grep -E '^(enable|disable|wants|harness|credential)[[:space:]]' | LC_ALL=C sort)" "$(fish_shows_texts "plugins ")"
  assert_equal $'--state\twhat was saved goes too' "$(fish_shows_texts "prune ")"
  assert_equal $'--state\twhat was saved goes too' "$(fish_shows_texts "discard ")"
  assert_equal $'default\tset the default harness' "$(fish_shows_texts "plugins harness ")"
  assert_equal $'default\tset the default credential plugin' "$(fish_shows_texts "plugins credential ")"
}
