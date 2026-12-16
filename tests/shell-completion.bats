#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
source "$ROOT/completions/oshbx.bash"
setup() { common_setup; }

commands() { sed -n 's/^COMMANDS="\(.*\)"$/\1/p' "$OSHBX"; }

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

# The last word of oshbx $1 offers $2 and nothing else.
assert_offers() {
  run completed "$1"
  assert_success
  assert_output "$(printf '%s\n' "${@:2}" | LC_ALL=C sort)"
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

@test "shell-completion: The words offered (The first word): every command, the agents, -v, --version and the directories, and nothing else" {
  local -a cmds
  workdir
  stub_agent claude
  stub_agent opencode
  read -r -a cmds <<<"$(commands)"
  assert_offers "" "${cmds[@]}" claude opencode -v --version three
  assert_offers o opencode
  assert_offers - -v --version
}

@test "shell-completion: The words offered (The word after pull): --force and the directories, and nothing else" {
  workdir
  assert_offers "pull " --force three
  assert_offers "pull --" --force
  assert_offers "pull t" three
}

@test "shell-completion: The words offered (A directory word): after push, stop, rebuild, discard, an agent or pull --force, the directories alone" {
  workdir
  stub_agent claude
  local cmd
  for cmd in push stop rebuild discard claude 'pull --force'; do assert_directories "$cmd"; done
  # shellcheck disable=SC2088  # literal: what the script must offer
  assert_offers "push ~/." '~/.' '~/..' '~/.config' '~/.local'
}

@test "shell-completion: The words offered (The word after prune): --volumes alone" {
  workdir
  assert_offers "prune " --volumes
  assert_offers "prune --" --volumes
}

@test "shell-completion: The words offered (A word that takes none): nothing after setup, ls, halt, diagnose, -v, --version or prune --volumes, or once a command has its directory" {
  workdir
  stub_agent claude
  local line
  for line in 'setup ' 'ls ' 'halt ' 'diagnose ' '-v ' '--version ' 'prune --volumes ' \
    'push three ' 'pull --force three ' 'claude three ' 'three ' 'push -'; do
    assert_offers "$line"
  done
}

@test "shell-completion: The words offered (The word after completion): bash, zsh and fish, and nothing else" {
  local file
  assert_offers "completion " bash fish zsh
  assert_offers "completion b" bash
  assert_offers "completion bash "
  for file in oshbx.bash _oshbx oshbx.fish; do
    run grep -c 'bash zsh fish' "$ROOT/completions/$file"
    assert_success
  done
}

@test "shell-completion: Completion scripts (Every command and option is named): each of the three scripts names every command, --force, --volumes, -v and --version" {
  local file word i
  local -a cmds opts
  read -r -a cmds <<<"$(commands)"
  ((${#cmds[@]} > 1)) || fail "COMMANDS was not read from the entry point"
  for file in oshbx.bash _oshbx oshbx.fish; do
    # Commands in the order of the entry point, because a missing pair exposes a dropped one.
    for ((i = 0; i < ${#cmds[@]} - 1; i++)); do
      run grep -cE "(^|[^a-z-])${cmds[i]} ${cmds[i + 1]}([^a-z-]|$)" "$ROOT/completions/$file"
      assert_success
    done
    # How each script offers --force, --volumes, -v and --version.
    case $file in
    oshbx.bash) opts=('--force)' '--volumes)' '-v --version') ;;
    _oshbx) opts=('-- --force' '-- --volumes' '-v --version') ;;
    oshbx.fish) opts=('-l force' '-l volumes' '-s v -l version') ;;
    esac
    for word in "${opts[@]}"; do
      run grep -cF -- "$word" "$ROOT/completions/$file"
      assert_success
    done
  done
}

@test "shell-completion: Completion scripts (An agent linked later): an agent linked into the agents folder after the script was loaded is offered" {
  local -a cmds
  workdir
  stub_agent claude
  read -r -a cmds <<<"$(commands)"
  assert_offers "" "${cmds[@]}" claude -v --version three
  mkdir -p -- "$BATS_TEST_TMPDIR/codex"
  ln -s "$BATS_TEST_TMPDIR/codex" "$OSHBX_CFG/agents/codex"
  assert_offers "" "${cmds[@]}" claude codex -v --version three
  assert_directories codex
}
