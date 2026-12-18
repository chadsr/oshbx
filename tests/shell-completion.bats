#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
# shellcheck source=../completions/oshbx.bash
source "$ROOT/completions/oshbx.bash"
setup() { common_setup; }

commands() { sed -n 's/^COMMANDS="\(.*\)"$/\1/p' "$OSHBX"; }
# The word and its help text go on a line each under the names that the script of zsh or of fish uses.
zsh_texts() { sed -n "s/^    '\([a-z-]*\):\(.*\)'$/\1\t\2/p" "$ROOT/completions/_oshbx"; }
fish_texts() { sed -n "/^function __fish_oshbx_[a-z]*\$/,/^end/{s/^    \([a-z-]*\) '\([^']*\)'.*/\1\t\2/p;}" "$ROOT/completions/oshbx.fish"; }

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
    _describe() { local -a d; d=("${(@P)2}"); print -l -- ${d%%:*}; }
    _directories() { print -r -- directories; }
    _files() { print -r -- files; }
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

# The word and its help text a line, as fish shows them for oshbx $1. Needs fish.
fish_shows_texts() {
  fish -c "source '$ROOT/completions/oshbx.fish'; complete -C 'oshbx $1'" </dev/null 2>/dev/null |
    awk -F '\t' 'NF == 2 && $2 != "Directory"' | LC_ALL=C sort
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

@test "shell-completion: The words offered (The first word): every command, the agents, -v, --version, --with, -w and the directories, and nothing else" {
  local -a cmds
  workdir
  stub_agent claude
  stub_agent opencode
  read -r -a cmds <<<"$(commands)"
  assert_offers "" "${cmds[@]}" claude opencode -v --version -w --with three
  assert_offers o opencode
  assert_offers - -v --version -w --with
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

@test "shell-completion: The words offered (After a value of with): --with, -w and the directories again, and, at the start of a session, the agents" {
  workdir
  stub_agent claude
  assert_offers "--with .env " --with -w claude three
  assert_offers "-w a --with b " --with -w claude three
  assert_offers "push --with .env " --with -w three
  assert_offers "push -w a -w b " --with -w three
  # A pair changes nothing about the position. The word after it completes as if nobody had typed the pair.
  assert_offers "--with .env claude " three
  assert_offers "push --with .env three "
  assert_offers "push --with .env ../" ../in ../one ../two
}

@test "shell-completion: The words offered (A directory word): after stop, rebuild, discard, an agent or pull --force, the directories alone" {
  workdir
  stub_agent claude
  local cmd
  for cmd in stop rebuild discard claude 'pull --force'; do assert_directories "$cmd"; done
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
    'plugins enable docker ' 'plugins disable docker ' \
    'push three ' 'pull --force three ' 'claude three ' 'three '; do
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

@test "shell-completion: The words offered (The word after plugins): enable and disable, and nothing else" {
  assert_offers "plugins " disable enable
  assert_offers "plugins e" enable
  assert_offers "plugins enable "
  assert_offers "plugins disable "
  # The same as text with no zsh or fish on the host.
  run grep -c -F "plugins) _describe 'command' subcmds" "$ROOT/completions/_oshbx"
  assert_success
  assert_output 1
  run grep -c -F -- "-n '__fish_oshbx_before plugins' -a '(__fish_oshbx_plugins)'" "$ROOT/completions/oshbx.fish"
  assert_success
  assert_output 1
}

@test "shell-completion: The help text of the commands (The same texts): each word has the same text in the script of zsh and in that of fish, and the script of bash holds none" {
  local word text
  assert_equal "$(zsh_texts)" "$(fish_texts)"
  while IFS=$'\t' read -r word text; do
    run grep -cF -- "$text" "$ROOT/completions/oshbx.bash"
    assert_failure
  done < <(zsh_texts)
}

@test "shell-completion: The help text of the commands (The first word in zsh and fish): every command has its help text, and the one of plugins says what it does" {
  local -a cmds
  read -r -a cmds <<<"$(commands)"
  assert_equal '' "$(zsh_texts | head -n "${#cmds[@]}" | grep -v $'\t.')"
  assert_equal '' "$(fish_texts | head -n "${#cmds[@]}" | grep -v $'\t.')"
  run zsh_texts
  assert_line $'plugins\tlist, enable or disable the bundled agents and plugins'
  run fish_texts
  assert_line $'plugins\tlist, enable or disable the bundled agents and plugins'
}

@test "shell-completion: The help text of the commands (The word after plugins in zsh and fish): enable says it turns agents or plugins on, and disable off" {
  run zsh_texts
  assert_line $'enable\tturn agents or plugins on'
  assert_line $'disable\tturn agents or plugins off'
  run fish_texts
  assert_line $'enable\tturn agents or plugins on'
  assert_line $'disable\tturn agents or plugins off'
}

@test "shell-completion: Completion scripts (Every command and option is named): each of the three scripts names every command, --force, --volumes, --with, -w, -v and --version" {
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
    # How each script offers its force, volumes, with and version flags, and -v.
    case $file in
    oshbx.bash) opts=('--force)' '--volumes)' '-v --version' '--with -w') ;;
    _oshbx) opts=('-- --force' '-- --volumes' '-v --version' '-- --with') ;;
    oshbx.fish) opts=('-l force' '-l volumes' '-s v -l version' '-s w -l with') ;;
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
  assert_offers "" "${cmds[@]}" claude -v --version -w --with three
  mkdir -p -- "$BATS_TEST_TMPDIR/codex"
  ln -s "$BATS_TEST_TMPDIR/codex" "$OSHBX_CFG/agents/codex"
  assert_offers "" "${cmds[@]}" claude codex -v --version -w --with three
  assert_directories codex
}

@test "shell-completion: The words offered (The first word), in zsh: every command, the agents, the options and the directories" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  local -a cmds
  stub_agent claude
  read -r -a cmds <<<"$(commands)"
  assert_offers_by zsh_completed "" "${cmds[@]}" claude -v --version --with -w directories
}

@test "shell-completion: The words offered (The word after each command), in zsh: the words of bash, and nothing after a name" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  local line
  stub_agent claude
  assert_offers_by zsh_completed "plugins " disable enable
  assert_offers_by zsh_completed "plugins enable "
  assert_offers_by zsh_completed "plugins enable docker "
  assert_offers_by zsh_completed "completion " bash fish zsh
  assert_offers_by zsh_completed "pull " --force directories
  assert_offers_by zsh_completed "pull --force " directories
  assert_offers_by zsh_completed "prune " --volumes
  assert_offers_by zsh_completed "push " --with -w directories
  assert_offers_by zsh_completed "stop " directories
  assert_offers_by zsh_completed "claude " directories
  for line in 'prune --volumes ' setup ls halt diagnose --version; do assert_offers_by zsh_completed "$line "; done
}

@test "shell-completion: The words offered (The value of with), in zsh: the shell completes the value" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  assert_offers_by zsh_completed "--with " files
  assert_offers_by zsh_completed "-w e" files
}

@test "shell-completion: The words offered (After a value of with), in zsh: the pairs go, and the agents and the options come back" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  stub_agent claude
  assert_offers_by zsh_completed "--with .env " claude --with -w directories
  assert_offers_by zsh_completed "-w a --with b " claude --with -w directories
  assert_offers_by zsh_completed "push --with .env " --with -w directories
  assert_offers_by zsh_completed "push -w a -w b " --with -w directories
  assert_offers_by zsh_completed "--with .env claude " directories
}

@test "shell-completion: The words offered (The first word), in fish: every command and the agents, and the commands that match a prefix" {
  command -v fish >/dev/null || skip "fish is not installed"
  local -a cmds
  workdir
  stub_agent claude
  stub_agent opencode
  read -r -a cmds <<<"$(commands)"
  assert_offers_by fish_words "" "${cmds[@]}" claude opencode three/
  assert_offers_by fish_words p plugins prune pull push
}

@test "shell-completion: The words offered (The word after each command), in fish: the words of bash, and nothing after a name" {
  command -v fish >/dev/null || skip "fish is not installed"
  local line
  workdir
  stub_agent claude
  assert_offers_by fish_words "plugins " disable enable
  assert_offers_by fish_words "plugins e" enable
  assert_offers_by fish_words "plugins enable "
  assert_offers_by fish_words "plugins enable docker "
  assert_offers_by fish_words "completion " bash fish zsh
  assert_offers_by fish_words "pull " three/
  assert_offers_by fish_words "pull --force " three/
  assert_offers_by fish_words "push " three/
  assert_offers_by fish_words "stop " three/
  assert_offers_by fish_words "claude " three/
  for line in 'prune ' setup ls halt diagnose --version; do assert_offers_by fish_words "$line "; done
}

@test "shell-completion: The words offered (The options), in fish: a dash brings the options of the place" {
  command -v fish >/dev/null || skip "fish is not installed"
  workdir
  assert_offers_by fish_completed "-" -v --version --with -w
  assert_offers_by fish_completed "pull -" --force
  assert_offers_by fish_completed "prune -" --volumes
  assert_offers_by fish_completed "push -" --with -w
}

@test "shell-completion: The words offered (The value of with), in fish: the shell completes the value" {
  command -v fish >/dev/null || skip "fish is not installed"
  workdir
  assert_offers_by fish_completed "--with " plain three/
}

@test "shell-completion: The words offered (After a value of with), in fish: the pairs go, and the agents and the directories come back" {
  command -v fish >/dev/null || skip "fish is not installed"
  workdir
  stub_agent claude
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
  assert_equal "$(zsh_texts | tail -n 2 | LC_ALL=C sort)" "$(fish_shows_texts "plugins ")"
}
