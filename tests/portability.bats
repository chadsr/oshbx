#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

host_side() {
  echo "$OSHBX"
  sed -n 's|^source "\$LIB/\(.*\)"$|\1|p' "$OSHBX" | sed "s|^|${OSHBX%/*}/lib/oshbx/|"
}
dockerfiles() { find "$ROOT/bases" "$ROOT/agents" "$ROOT/plugins" -name Dockerfile | LC_ALL=C sort; }

@test "portability: The host side is bash (The lint reads it as bash): the entry point starts with env bash, each file it sources says that it is bash, and the lint covers both" {
  local -a side=()
  local f
  run head -n 1 "$OSHBX"
  assert_output '#!/usr/bin/env bash'
  mapfile -t side < <(host_side)
  ((${#side[@]} > 2))
  for f in "${side[@]:1}"; do
    run head -n 1 "$f"
    assert_output '# shellcheck shell=bash'
  done
  assert_file_matches "$ROOT/hk.pkl" '^  \["shellcheck"\] = Builtins\.shellcheck$'
}

@test "portability: The sandbox side is POSIX sh (Parsed as sh): the text oshbx sends to the sandbox parses under sh -n" {
  local -a files=()
  local f
  for f in "$ROOT"/agents/*/sandbox.sh "$ROOT"/plugins/*/sandbox.sh; do [[ ! -f "$f" ]] || files+=("$f"); done
  files+=("$ROOT/lib/oshbx/sandbox.sh")
  run sh -n < <(cat "${files[@]}")
  assert_success
  run head -n 2 "$ROOT/lib/oshbx/sandbox.sh"
  assert_line '#!/bin/sh'
  assert_line '# shellcheck shell=sh'
}

@test "portability: The sandbox side is POSIX sh (Ash): tests/image.sh runs the text in the alpine image, under its sh" {
  assert_file_contains "$ROOT/tests/image.sh" 'sh -n /tmp/oshbx-sandbox.sh'
  assert_file_contains "$ROOT/tests/image.sh" 'sh -c "$text" oshbx marker-read'
  assert_file_contains "$ROOT/tests/image.sh" 'cat "$root/lib/oshbx/sandbox.sh"'
  assert_file_matches "$ROOT/bases/alpine/Dockerfile" '^FROM alpine:'
}

@test "portability: The sandbox side is POSIX sh (Read as ash): the lint reads the sandbox side as busybox ash, on top of sh" {
  assert_file_matches "$ROOT/hk.pkl" '^  \["shellcheck-busybox"\] = new Step \{$'
  assert_file_matches "$ROOT/hk.pkl" '^    glob = List\("lib/oshbx/sandbox\.sh", "agents/\*/sandbox\.sh", "plugins/\*/sandbox\.sh"\)$'
  assert_file_matches "$ROOT/hk.pkl" '^    check = "shellcheck --shell=busybox \{\{files\}\}"$'
}

@test "portability: The image layers are POSIX sh (A bashism in a layer): the lint reads each RUN line as sh, and nothing tells it otherwise" {
  local -a dfs=()
  local f
  assert_file_matches "$ROOT/hk.pkl" '^  \["hadolint"\] = Builtins\.hadolint$'
  mapfile -t dfs < <(dockerfiles)
  ((${#dfs[@]} >= 3))
  # Ensure no SHELL instruction switches RUN lines away from /bin/sh.
  run grep -i -E '^SHELL ' "${dfs[@]}"
  assert_failure
  for f in "$ROOT"/*/*/image/*.sh; do
    run sh -n "$f"
    assert_success
  done
}

@test "portability: The tests are bash (A test file): every test file, helper and mock starts with env bash" {
  local f
  for f in "$TESTS_DIR"/*.bats "$TESTS_DIR"/*.bash "$TESTS_DIR"/*.sh "$TESTS_DIR"/bin/*; do
    [[ -f "$f" ]] || continue
    run head -n 1 "$f"
    assert_output '#!/usr/bin/env bash'
  done
}

@test "portability: Every executable says its interpreter (An executable without one): the lint refuses it, and every executable of the tree has a shebang" {
  local -a found=()
  local f
  assert_file_matches "$ROOT/hk.pkl" '^  \["check-executables-have-shebangs"\] = Builtins\.check_executables_have_shebangs$'
  while IFS= read -r -d '' f; do found+=("$f"); done < <(find "$ROOT" -path "$ROOT/.git" -prune -o -type f -perm -u+x -print0)
  [[ " ${found[*]} " == *" $OSHBX "* ]]
  for f in "${found[@]}"; do
    run head -c 2 "$f"
    assert_output '#!'
  done
}

@test "portability: What oshbx needs on the host (The requirements in the README): each of them is named" {
  local need readme="$ROOT/README.md"
  assert_file_exists "$readme"
  for need in 'Linux with coreutils and findutils' 'GNU or busybox' 'bash 4\.4' '`flock`' 'util-linux' 'git 2\.38' '`jq`' \
    'Docker' '`openshell` CLI' 'gateway' 'allow_driver_config = true'; do
    assert_file_matches "$readme" "$need"
  done
}

@test "portability: The host side runs on busybox (Tested on busybox): where the tests are set to run on busybox, coreutils, findutils and flock on PATH are busybox's" {
  local t
  [[ -n "${OSHBX_TEST_BUSYBOX:-}" ]] || skip "not a busybox host"
  # GNU tools answer --version. The busybox ones refuse it.
  for t in cp find stat sha256sum xargs flock; do
    run "$t" --version
    assert_failure
  done
}
