#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

@test "extra-checkouts: Declaring an extra checkout (A declared checkout is synced): it is pushed after the project, and its edits come back with the pull" {
  local d="$BATS_TEST_TMPDIR/proj" store="$BATS_TEST_TMPDIR/store" n
  ready proj a b
  agent_binary a 'true'
  oshbx "$d"
  declared_store
  echo agent >>"$(sb "$d")/b"
  n="$(sb_name "$d")"
  forget_calls
  run oshbx "$d" push
  assert_success
  assert_output --regexp "push .* -> ${n}:/sandbox/mine-one"
  assert_output --partial "no mount for /sandbox/mine-one, a directory oshbx syncs: replacing $n"
  pulled_before_replaced
  assert_file_contains "$d/b" agent
  assert_equal "$(checkout_mount "$d")
$(mount_entry "$n-checkout.mine.one" /sandbox/mine-one)" "$(mounts)"
  run grep -n -E '^==> push ' <<<"$output"
  assert_success
  assert_equal 2 "${#lines[@]}"
  [[ "${lines[0]}" == *":/sandbox/proj ("* ]]
  [[ "${lines[1]}" == *":/sandbox/mine-one ("* ]]
  assert_file_contains "$OSHBX_STATE_DIR/$n.mine-one.env" '^target=/sandbox/mine-one$'
  assert_file_exists "$OSHBX_TEST_ROOT/mine-one/s.md"
  echo agent >>"$OSHBX_TEST_ROOT/mine-one/s.md"
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$store/s.md" agent
  assert_file_not_contains "$d/a" agent
}

@test "extra-checkouts: Lines are checked (A line that does not pass): oshbx warns, leaves the first out, and syncs the second" {
  local d="$BATS_TEST_TMPDIR/proj" store="$BATS_TEST_TMPDIR/store"
  ready proj a
  git init -q -b main "$store"
  echo spec >"$store/s.md"
  git -C "$store" add s.md
  git -C "$store" commit -qm init
  write_plugin mine <<PLUGIN
mine_checkouts() {
  printf 'bad id\t$store\t/sandbox/x\ngone\t$BATS_TEST_TMPDIR/nowhere\t/sandbox/x\nnotbelow\t$store\telsewhere/x\n'
  printf 'dots\t$store\t/sandbox/../x\nnested\t$store\t/sandbox/dir/x\nhostproject\t$d\t/sandbox/x\n'
  printf 'inproject\t$store\t/sandbox/proj\n'
  printf 'ok\t$store\t/sandbox/mine-ok\nagain\t$store\t/sandbox/mine-ok\n'
}
PLUGIN
  run oshbx "$d" push
  assert_success
  assert_output --partial 'checkout bad id of plugin mine is not synced'
  assert_output --partial 'checkout gone of plugin mine is not a git checkout at'
  assert_output --partial 'checkout notbelow of plugin mine is not synced: elsewhere/x is not a directory'
  assert_output --partial 'checkout dots of plugin mine is not synced: /sandbox/../x is not a directory directly'
  assert_output --partial 'checkout nested of plugin mine is not synced: /sandbox/dir/x is not a directory directly'
  assert_output --partial 'checkout hostproject of plugin mine overlaps the project'
  assert_output --partial 'checkout inproject of plugin mine overlaps the project'
  assert_output --partial 'checkout again of plugin mine is not synced: /sandbox/mine-ok is the sandbox directory'
  assert_file_contains "$OSHBX_STATE_DIR/$(sb_name "$d").mine-ok.env" '^target=/sandbox/mine-ok$'
  assert_file_exists "$OSHBX_TEST_ROOT/mine-ok/s.md"
  run bash -c 'find "$1" -name "$2" | wc -l' _ "$OSHBX_STATE_DIR" "$(sb_name "$d").mine-*.env"
  assert_output 1
}

@test "extra-checkouts: A failing hook is a warning (The hook fails): oshbx warns, and the push goes on without its checkouts" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin mine <<'PLUGIN'
mine_checkouts() { echo "its output does not count" >&2; return 1; }
PLUGIN
  run oshbx "$d" push
  assert_success
  assert_output --partial 'the checkouts hook of plugin mine failed (exit 1); its checkouts are not synced'
  assert_output --partial 'pushed: main'
}

@test "extra-checkouts: A failing hook is a warning (Nothing resolved): a plugin whose tool on the host prints nothing: oshbx warns, leaves the checkout out, and pushes the project" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin mine <<'PLUGIN'
mine_checkouts() {
  local out
  out="$(openspec context --json 2>/dev/null)" || true
  [[ -n "$out" ]] || { echo "WARNING: the tool printed nothing for the checkout of plugin mine; it is not synced" >&2; return 0; }
  printf 'one\t%s\t/sandbox/mine-one\n' "$out"
}
PLUGIN
  export MOCK_OPENSPEC_RC=2
  run oshbx "$d" push
  assert_success
  assert_output --partial 'the tool printed nothing for the checkout of plugin mine; it is not synced'
  assert_output --partial 'pushed: main'
  assert_file_not_exists "$OSHBX_STATE_DIR/$(sb_name "$d").mine-one.env"
}

@test "extra-checkouts: State file and lock (The lock is held): a push that finds it says that the checkout is being synced by another session" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  declared_store
  mkdir -p -- "$OSHBX_STATE_DIR"
  exec 8>"$OSHBX_STATE_DIR/mine-one.lock"
  flock -n 8
  run oshbx "$d" push
  exec 8>&-
  assert_failure
  assert_output --partial 'checkout mine-one is being synced by another oshbx session; try again when it is done'
  assert_output --partial 'pushed: main'
  assert_file_not_exists "$OSHBX_STATE_DIR/$(sb_name "$d").mine-one.env"
}

@test "extra-checkouts: State file and lock (A state file that names no sandbox directory): oshbx refuses it, the file stays, and the message says what to do" {
  local d="$BATS_TEST_TMPDIR/proj" st
  project proj a
  git init -q -b main "$BATS_TEST_TMPDIR/b"
  st="$OSHBX_STATE_DIR/$(sb_name "$d").mine-a.env"
  printf 'dir=%s/b\n' "$BATS_TEST_TMPDIR" >"$st"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'mine-a.env comes from an older version and lacks a target= line'
  assert_output --partial 'delete the file to drop what the sandbox holds of that checkout'
  assert_file_exists "$st"
}

@test "extra-checkouts: Synced like the project (A store of its own): the project is pushed with its hooks, then the checkout without them" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  declared_store
  cat >>"$OSHBX_CFG/plugins/mine/plugin.sh" <<'PLUGIN'
mine_push_post() { log "the hook ran in $(basename -- "$PWD")"; }
PLUGIN
  run oshbx "$d" push
  assert_success
  assert_line '==> the hook ran in proj'
  run grep -c 'the hook ran' <<<"$output"
  assert_output 1
  assert_equal main "$(state_of "$d" branch)"
  assert_file_contains "$OSHBX_STATE_DIR/$(sb_name "$d").mine-one.env" '^branch=main$'
  assert_equal "$(git -C "$BATS_TEST_TMPDIR/store" rev-parse HEAD)" \
    "$(sed -n 's/^host_head=//p' "$OSHBX_STATE_DIR/$(sb_name "$d").mine-one.env")"
}

@test "extra-checkouts: Only a push, a rebuild and a session read what the hooks find (Pull, stop and discard): no checkouts hook runs" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin mine <<'PLUGIN'
mine_checkouts() { openspec context --json; }
PLUGIN
  run oshbx "$d" stop
  assert_success
  run oshbx "$d" discard
  assert_success
  assert_not_called 'openspec context'
  run oshbx "$d" pull
  assert_success
  assert_not_called 'openspec context'
}

@test "extra-checkouts: A host checkout that is gone (One of two is gone): oshbx warns for that one, and the other is pulled" {
  local d="$BATS_TEST_TMPDIR/proj" n="$BATS_TEST_TMPDIR" head tree
  ready proj a
  printf 'dir=%s/a\ntarget=/sandbox/mine-a\nbase_tree=4b825dc642cb6eb9a060e54bf8d69288fbee4904\n' "$n" \
    >"$OSHBX_STATE_DIR/$(sb_name "$d").mine-a.env"
  git init -q -b main "$n/b"
  echo spec >"$n/b/s.md"
  git -C "$n/b" add s.md
  git -C "$n/b" commit -qm init
  head="$(git -C "$n/b" rev-parse HEAD)"
  tree="$(git -C "$n/b" rev-parse 'HEAD^{tree}')"
  git clone -q "$n/b" "$OSHBX_TEST_ROOT/mine-b"
  echo pulled >>"$OSHBX_TEST_ROOT/mine-b/s.md"
  printf 'dir=%s/b\ntarget=/sandbox/mine-b\nbranch=main\nhost_head=%s\nbase_tree=%s\n' "$n" "$head" "$tree" \
    >"$OSHBX_STATE_DIR/$(sb_name "$d").mine-b.env"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "mine-a.env: its host checkout $n/a has disappeared. The work stays in $(sb_name "$d")"
  assert_file_contains "$n/b/s.md" pulled
  assert_file_exists "$OSHBX_STATE_DIR/$(sb_name "$d").mine-b.env"
  assert_file_exists "$OSHBX_STATE_DIR/$(sb_name "$d").mine-a.env"
}

@test "extra-checkouts: Not replaced while a host checkout is gone (A replacement refused): nothing is deleted, and the message names the two ways out" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  gone_checkout_state "$d"
  export MOCK_SANDBOX_START_FAIL=boom
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'has disappeared. This command stops before it deletes anything.'
  assert_output --partial "Restore it and run 'oshbx pull $d'"
  assert_output --partial "oshbx discard $d"
  assert_not_called 'openshell sandbox delete'
}

@test "extra-checkouts: State file and lock (An empty state file): a pull and a stop skip that checkout, and nothing blocks" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  name="$(sb_name "$d")"
  : >"$OSHBX_STATE_DIR/$name.mine-one.env"
  forget_calls
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
  assert_not_called 'openshell sandbox download .* /sandbox/mine-one/'
  run oshbx "$d" stop
  assert_success
  assert_not_called 'openshell sandbox download .* /sandbox/mine-one/'
  assert_file_exists "$OSHBX_STATE_DIR/$name.mine-one.env"
}
