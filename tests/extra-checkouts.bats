#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

# Make a committed store with one spec, and print its path.
made_store() {
  local store="$BATS_TEST_TMPDIR/store"
  git init -q -b main "$store"
  echo spec >"$store/s.md"
  git -C "$store" add s.md
  git -C "$store" commit -qm init
  echo "$store"
}
# Push the projects $2.., whose sandboxes sync the checkout $1 at /sandbox/mine-<project>.
syncing_store() {
  local store="$1" p d
  write_plugin mine <<PLUGIN
mine_checkouts() { printf 'one\t$store\t/sandbox/mine-%s\n' "\$(basename -- "\$TOP")"; }
PLUGIN
  for p in "${@:2}"; do
    ready "$p" a
    oshbx "$BATS_TEST_TMPDIR/$p" push || fail "the push of $p failed"
  done
  # The mock has one root for all sandboxes, emptied by each push. Give each project its checkouts back.
  for p in "${@:2}"; do
    d="$OSHBX_TEST_ROOT/$p"
    rm -rf -- "$d" "$OSHBX_TEST_ROOT/mine-$p"
    git clone -q "$BATS_TEST_TMPDIR/$p" "$d"
    git clone -q "$store" "$OSHBX_TEST_ROOT/mine-$p"
  done
}

@test "extra-checkouts: Declaring an extra checkout (A declared checkout is synced): it is pushed after the project as a plain directory, and its edits come back with the pull" {
  local d="$BATS_TEST_TMPDIR/proj" store="$BATS_TEST_TMPDIR/store" n
  local -a pushes=()
  ready proj a b
  harness_binary a 'true'
  oshbx "$d"
  declared_store
  echo agent >>"$(sb "$d")/b"
  n="$(sb_name "$d")"
  forget_calls
  run oshbx "$d" push
  assert_success
  assert_output --regexp "push .* -> ${n}:/sandbox/mine-one"
  refute_output --partial 'replacing'
  assert_file_contains "$d/b" agent
  # The project goes in first, and the extra checkout after it.
  mapfile -t pushes < <(grep -E '^==> push ' <<<"$output")
  assert_equal 2 "${#pushes[@]}"
  [[ "${pushes[0]}" == *":/sandbox/proj ("* ]]
  [[ "${pushes[1]}" == *":/sandbox/mine-one ("* ]]
  assert_not_called 'openshell sandbox delete'
  assert_equal '' "$(mounts)"
  assert_not_called '^docker volume'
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
  run bash -c 'find "$1" -name "$2" | wc -l | tr -d " "' _ "$OSHBX_STATE_DIR" "$(sb_name "$d").mine-*.env"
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
  trust mine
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

@test "extra-checkouts: The ignored paths a push sends (The project alone): --with .env reaches the project's checkout, and the extra checkout gets nothing for it" {
  local d="$BATS_TEST_TMPDIR/proj" store="$BATS_TEST_TMPDIR/store"
  ready proj a
  declared_store
  # The store ignores a file of that name too, which must not go in either.
  printf '.env\n' >"$d/.gitignore"
  printf 'KEY=project\n' >"$d/.env"
  printf '.env\n' >"$store/.gitignore"
  printf 'KEY=store\n' >"$store/.env"
  run oshbx "$d" push --with .env
  assert_success
  assert_file_contains "$OSHBX_TEST_ROOT/proj/.env" 'KEY=project'
  assert_not_exists "$OSHBX_TEST_ROOT/mine-one/.env"
}

@test "extra-checkouts: The ignored paths a push sends (An extra checkout with paths of its own): the oshbx.with of the store sends its path there, and nowhere else" {
  local d="$BATS_TEST_TMPDIR/proj" store="$BATS_TEST_TMPDIR/store"
  ready proj a
  declared_store
  printf '.env\n' >"$d/.gitignore"
  printf 'KEY=project\n' >"$d/.env"
  printf '.env\n' >"$store/.gitignore"
  printf 'KEY=store\n' >"$store/.env"
  git -C "$store" config --local --add oshbx.with .env
  run oshbx "$d" push
  assert_success
  assert_file_contains "$OSHBX_TEST_ROOT/mine-one/.env" 'KEY=store'
  assert_not_exists "$OSHBX_TEST_ROOT/proj/.env"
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
  assert_output --partial 'has disappeared: nothing was deleted.'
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

@test "extra-checkouts: A pull from the directory of a checkout (Sandboxes that sync the checkout): the edits of both sandboxes come back, and neither project is pulled" {
  local store d1="$BATS_TEST_TMPDIR/p1" d2="$BATS_TEST_TMPDIR/p2"
  store="$(made_store)"
  syncing_store "$store" p1 p2
  echo by-p1 >"$OSHBX_TEST_ROOT/mine-p1/p1.md"
  echo by-p2 >"$OSHBX_TEST_ROOT/mine-p2/p2.md"
  echo agent >>"$OSHBX_TEST_ROOT/p1/a"
  echo agent >>"$OSHBX_TEST_ROOT/p2/a"
  run oshbx "$store" pull
  assert_success
  assert_output --partial "==> pull from $(sb_name "$d1"):/sandbox/mine-p1"
  assert_output --partial "==> pull from $(sb_name "$d2"):/sandbox/mine-p2"
  run grep -c '^==> pull from ' <<<"$output"
  assert_output 2
  assert_file_contains "$store/p1.md" by-p1
  assert_file_contains "$store/p2.md" by-p2
  assert_file_not_contains "$d1/a" agent
  assert_file_not_contains "$d2/a" agent
}

@test "extra-checkouts: A pull from the directory of a checkout (A directory with a sandbox of its own): oshbx pulls from both sandboxes" {
  local d1="$BATS_TEST_TMPDIR/p1" d2="$BATS_TEST_TMPDIR/p2"
  syncing_store "$d1" p1 p2
  echo agent >>"$OSHBX_TEST_ROOT/p1/a"
  echo by-p2 >"$OSHBX_TEST_ROOT/mine-p2/p2.md"
  run oshbx "$d1" pull
  assert_success
  assert_output --partial "==> pull from $(sb_name "$d1"):/sandbox/p1"
  assert_output --partial "==> pull from $(sb_name "$d2"):/sandbox/mine-p2"
  assert_file_contains "$d1/a" agent
  assert_file_exists "$d1/p2.md"
}

@test "extra-checkouts: The sandboxes are left as they were found (A sandbox that runs): the checkout is pulled from it alongside the session, and it isn't stopped" {
  local store n1 n2
  store="$(made_store)"
  syncing_store "$store" p1 p2
  n1="$(sb_name "$BATS_TEST_TMPDIR/p1")"
  n2="$(sb_name "$BATS_TEST_TMPDIR/p2")"
  rm -f -- "$OSHBX_TEST_SBOX/$n1.stopped" "$OSHBX_TEST_SBOX/$n2.stopped"
  exec 8>"$OSHBX_STATE_DIR/$n1.a.999999.lock"
  flock 8
  echo by-p1 >"$OSHBX_TEST_ROOT/mine-p1/p1.md"
  forget_calls
  run oshbx "$store" pull
  exec 8>&-
  assert_success
  assert_file_exists "$store/p1.md"
  assert_not_called 'openshell sandbox stop'
}

@test "extra-checkouts: The sandboxes are left as they were found (A sandbox that was stopped): the pull starts it, pulls the checkout, then stops it again" {
  local store n1 n2
  store="$(made_store)"
  syncing_store "$store" p1 p2
  n1="$(sb_name "$BATS_TEST_TMPDIR/p1")"
  n2="$(sb_name "$BATS_TEST_TMPDIR/p2")"
  rm -f -- "$OSHBX_TEST_SBOX/$n2.stopped"
  echo by-p1 >"$OSHBX_TEST_ROOT/mine-p1/p1.md"
  run oshbx "$store" pull
  assert_success
  assert_file_exists "$store/p1.md"
  run grep -o -E '^==> sandbox (start|stop): .*' <<<"$output"
  assert_output "==> sandbox start: $n1
==> sandbox stop: $n1"
  assert_file_exists "$OSHBX_TEST_SBOX/$n1.stopped"
  assert_not_exists "$OSHBX_TEST_SBOX/$n2.stopped"
}

@test "extra-checkouts: A pull that fails for one sandbox (One of two fails): oshbx pulls from the other, exits with 1, and the message gives the project that failed" {
  local store d1="$BATS_TEST_TMPDIR/p1"
  store="$(made_store)"
  syncing_store "$store" p1 p2
  sed_i '/^target=/d' "$OSHBX_STATE_DIR/$(sb_name "$d1").mine-one.env"
  echo by-p1 >"$OSHBX_TEST_ROOT/mine-p1/p1.md"
  echo by-p2 >"$OSHBX_TEST_ROOT/mine-p2/p2.md"
  run oshbx "$store" pull
  assert_failure
  assert_output --partial 'lacks a target= line'
  assert_output --partial "the checkout was not pulled from $(sb_name "$d1"), the sandbox of $d1. Run 'oshbx pull $d1'"
  assert_not_exists "$store/p1.md"
  assert_file_exists "$store/p2.md"
}

@test "extra-checkouts: A pull that fails for one sandbox (A sandbox that is busy): oshbx says so, pulls from the other, and exits with 1" {
  local store d1="$BATS_TEST_TMPDIR/p1" n1
  store="$(made_store)"
  syncing_store "$store" p1 p2
  n1="$(sb_name "$d1")"
  exec 7>"$OSHBX_STATE_DIR/$n1.sync.lock"
  flock 7
  harness_binary sleep 'exit 0'
  echo by-p1 >"$OSHBX_TEST_ROOT/mine-p1/p1.md"
  echo by-p2 >"$OSHBX_TEST_ROOT/mine-p2/p2.md"
  run oshbx "$store" pull
  exec 7>&-
  assert_failure
  assert_output --partial "another oshbx command has held the sync lock of $n1 for a minute"
  assert_output --partial "the checkout was not pulled from $n1, the sandbox of $d1"
  assert_not_exists "$store/p1.md"
  assert_file_exists "$store/p2.md"
}

@test "extra-checkouts: A pull that fails for one sandbox (The message gives the project): the messages of a sandbox that does not start give its project, and not the checkout" {
  local store d1="$BATS_TEST_TMPDIR/p1"
  store="$(made_store)"
  syncing_store "$store" p1 p2
  export MOCK_SANDBOX_START_FAIL=1
  run oshbx "$store" pull
  assert_failure
  assert_output --partial "'oshbx discard $d1' saves what the sandbox holds under a ref"
  run grep -F -- "oshbx discard $store" <<<"$output"
  assert_failure
}

@test "extra-checkouts: A pull that fails for one sandbox (A checkout that another session syncs): the pull says so, exits with 1, and stops no sandbox" {
  local store d1="$BATS_TEST_TMPDIR/p1"
  store="$(made_store)"
  syncing_store "$store" p1 p2
  exec 8>"$OSHBX_STATE_DIR/mine-one.lock"
  flock 8
  forget_calls
  run oshbx "$store" pull
  exec 8>&-
  assert_failure
  assert_output --partial 'checkout mine-one is being synced by another oshbx session; try again when it is done'
  assert_output --partial "the checkout was not pulled from $(sb_name "$d1"), the sandbox of $d1"
  assert_not_called 'openshell sandbox stop'
}

@test "extra-checkouts: A pull that fails for one sandbox (A sandbox that is gone): the pull says so, exits with 1, and the next pull passes over that checkout" {
  local store d1="$BATS_TEST_TMPDIR/p1" n1
  store="$(made_store)"
  syncing_store "$store" p1 p2
  n1="$(sb_name "$d1")"
  rm -f -- "$OSHBX_TEST_SBOX/$n1"
  echo by-p2 >"$OSHBX_TEST_ROOT/mine-p2/p2.md"
  run oshbx "$store" pull
  assert_failure
  assert_output --partial "$n1:/sandbox/mine-p1 is gone: its unsynced changes are lost"
  assert_output --partial "the checkout was not pulled from $n1, the sandbox of $d1"
  assert_file_contains "$OSHBX_STATE_DIR/$n1.mine-one.env" '^base_tree=$'
  assert_file_exists "$store/p2.md"
  run oshbx "$store" pull
  assert_success
  run grep -c -E 'is gone|not pulled' <<<"$output"
  assert_output 0
}

@test "extra-checkouts: The other commands in that directory (Stop in the directory of a checkout): no sandbox that syncs it is stopped" {
  local store
  store="$(made_store)"
  syncing_store "$store" p1 p2
  forget_calls
  run oshbx "$store" stop
  assert_success
  assert_not_called 'openshell sandbox stop'
}
