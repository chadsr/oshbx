#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

store_plugin() {
  write_plugin p <<'PLUGIN'
p_checkouts() { [[ -n "${DECLARE:-}" && -f "$DECLARE" ]] || return 0; printf 's\t%s\t/sandbox/store\n' "$STORE"; }
PLUGIN
  export STORE="$BATS_TEST_TMPDIR/store" DECLARE="$BATS_TEST_TMPDIR/declare"
  git init -q -b main "$STORE"
  git -C "$STORE" commit -q --allow-empty -m init
}

@test "sandbox-lifecycle: A repository oshbx can work with (A shallow clone): oshbx stops and says to run git fetch --unshallow first" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  git clone -q --depth 1 "file://$d" "$BATS_TEST_TMPDIR/shallow"
  run oshbx "$BATS_TEST_TMPDIR/shallow" push
  assert_failure
  assert_output --partial 'shallow clone'
  assert_output --partial 'git fetch --unshallow'
}

@test "sandbox-lifecycle: A repository oshbx can work with (Not a repository): oshbx stops and says that it needs git to carry commits back" {
  mkdir -p -- "$BATS_TEST_TMPDIR/plain"
  run oshbx "$BATS_TEST_TMPDIR/plain" push
  assert_failure
  assert_output --partial "not a git repository: $BATS_TEST_TMPDIR/plain (oshbx needs git to carry commits back)"
}

@test "sandbox-lifecycle: A repository oshbx can work with (The home directory): oshbx refuses to sandbox it" {
  git init -q -b main "$HOME"
  git -C "$HOME" commit -q --allow-empty -m init
  run bash -c 'cd -- "$1" && bash "$2" push' _ "$HOME" "$OSHBX"
  assert_failure
  assert_output --partial "refusing to sandbox '$HOME'"
}

@test "sandbox-lifecycle: A repository with no commit (No commit): oshbx stops and says to run git commit --allow-empty -m init first" {
  local d="$BATS_TEST_TMPDIR/proj"
  git init -q -b main "$d"
  run oshbx "$d" push
  assert_failure
  assert_output --partial 'no commits'
  assert_output --partial 'git commit --allow-empty -m init'
  assert_file_not_exists "$OSHBX_TEST_SBOX/$(sb_name "$d")"
}

# Rebuild the sandbox of a repository in the directory $1. NAME is the name oshbx gave it.
rebuild_name() {
  ready "$1"
  run oshbx "$BATS_TEST_TMPDIR/$1" rebuild
  assert_success
  NAME="$(sed -n 's/^openshell sandbox create .* --name \([^ ]*\) .*/\1/p' "$MOCK_LOG")"
}

@test "sandbox-lifecycle: Name of a sandbox (A long directory name): the sandbox is named with 19 characters, and the checkout keeps the whole name" {
  rebuild_name a-very-longname
  assert_equal 19 "${#NAME}"
  assert_output --partial -- '-> /sandbox/a-very-longname'
}

@test "sandbox-lifecycle: Name of a sandbox (A short directory name): the directory App gives app-, then 6 hex digits" {
  rebuild_name App
  assert_matches "$NAME" '^app-[0-9a-f]{6}$'
}

@test "sandbox-lifecycle: Name of a sandbox (A name with other characters): the directory My_Project (2) gives a name that starts with my-project-2-" {
  rebuild_name 'My_Project (2)'
  assert_matches "$NAME" '^my-project-2-[0-9a-f]{6}$'
}

@test "sandbox-lifecycle: Name of a sandbox (A dash next to other characters): the directory a-_b gives a name that starts with a-b-" {
  rebuild_name a-_b
  assert_matches "$NAME" '^a-b-[0-9a-f]{6}$'
}

@test "sandbox-lifecycle: Name of a sandbox (A cut at a dash): the directory abc-def-ghi-jkl gives a name that starts with abc-def-ghi-" {
  rebuild_name abc-def-ghi-jkl
  assert_matches "$NAME" '^abc-def-ghi-[0-9a-f]{6}$'
}

@test "sandbox-lifecycle: Name of a sandbox (A name without a letter or a digit): the directory (_) gives a name that starts with repo-" {
  rebuild_name '(_)'
  assert_matches "$NAME" '^repo-[0-9a-f]{6}$'
}

@test "sandbox-lifecycle: Name of a sandbox (A name with other characters): push, a session, pull, an extra checkout, prune and discard go through with the name of 19 characters" {
  local d name copy
  ready '_My_Project Number (2)-x' a
  d="$BATS_TEST_TMPDIR/_My_Project Number (2)-x"
  name="$(sb_name "$d")"
  assert_matches "$name" '^my-project-n-[0-9a-f]{6}$'
  copy="$OSHBX_STATE_DIR/$name.state/sandbox/.local/share/mine.tzst"
  store_plugin
  touch "$DECLARE"
  printf 'persist /sandbox/.local/share/mine\n' | conf_plugin mine
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'mkdir -p "$OSHBX_TEST_ROOT/.local/share/mine"; echo "a session" >"$OSHBX_TEST_ROOT/.local/share/mine/notes"'
  run oshbx "$d" push
  assert_success
  assert_output --partial "push $d -> $name:/sandbox/my-project-number-2-x"
  assert_output --partial " -> $name:/sandbox/store ("
  assert_file_exists "$OSHBX_STATE_DIR/$name.p-s.env"
  run oshbx "$d"
  assert_success
  assert_equal 'a session' "$(saved "$copy" notes)"
  echo agent >>"$(sb "$d")/a"
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$d/a" agent
  echo more >>"$(sb "$d")/a"
  run oshbx "$d" discard
  assert_success
  assert_output --partial "its tree is kept in refs/oshbx-sync/$name.discarded-"
  assert_output --partial "discarded: the next oshbx starts $name from your working tree"
  run git -C "$d" for-each-ref --format='%(refname)' "refs/oshbx-sync/$name.discarded-*"
  assert_equal 1 "${#lines[@]}"
  assert_not_exists "$OSHBX_STATE_DIR/$name.p-s.env"
  listed "$d" "$d"
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output --partial "==> pruned: $name ($d)"
  assert_not_exists "$OSHBX_TEST_SBOX/$name"
  assert_equal 'a session' "$(saved "$copy" notes)"
}

@test "sandbox-lifecycle: A name two repositories share (Another repository has the name): oshbx stops before it touches a sandbox, and gives the two directories" {
  local d="$BATS_TEST_TMPDIR/proj" other="$BATS_TEST_TMPDIR/elsewhere" name
  ready proj
  name="$(sb_name "$d")"
  printf 'dir=%s\ntarget=/sandbox/proj\n' "$other" >"$OSHBX_STATE_DIR/$name.env"
  forget_calls
  run oshbx "$d" push
  assert_failure
  assert_output --partial "ERROR: the sandbox $name belongs to $other, not to $d"
  run oshbx "$d" discard
  assert_failure
  assert_output --partial "ERROR: the sandbox $name belongs to $other, not to $d"
  assert_not_called 'openshell sandbox create'
  assert_not_called 'openshell sandbox upload'
  assert_not_called 'openshell sandbox delete'
  assert_file_exists "$OSHBX_STATE_DIR/$name.env"
}

@test "sandbox-lifecycle: A name two repositories share (The state file records this repository): the command goes on" {
  local d="$BATS_TEST_TMPDIR/proj" name
  ready proj a
  name="$(sb_name "$d")"
  printf 'dir=%s\ntarget=/sandbox/proj\nbranch=\nhost_head=\nbase_tree=\n' "$(readlink -f -- "$d")" >"$OSHBX_STATE_DIR/$name.env"
  run oshbx "$d" push
  assert_success
}

@test "sandbox-lifecycle: One sandbox for every harness that is on (Harnesses that share the sandbox): one sandbox receives the push, and its image holds both harnesses" {
  local d="$BATS_TEST_TMPDIR/proj" a b
  ready proj
  stub_harness b
  a="$OSHBX_CFG/plugins/a/image"
  b="$OSHBX_CFG/plugins/b/image"
  mkdir -p -- "$a" "$b" "$OSHBX_CFG"
  printf 'harness=a\n' >>"$OSHBX_CFG/config"
  # shellcheck disable=SC2016  # the stub runs this
  printf 'ARG BASE\nFROM ${BASE}\n' >"$a/Dockerfile"
  # shellcheck disable=SC2016  # the stub runs this
  printf 'ARG BASE\nFROM ${BASE}\n' >"$b/Dockerfile"
  : >"$a/a-marker"
  : >"$b/b-marker"
  trust a
  trust b
  run oshbx "$d" rebuild
  assert_success
  run grep -c '^openshell sandbox create' "$MOCK_LOG"
  assert_output 1
  run grep -c '^openshell sandbox create .* --name '"$(sb_name "$d")"' ' "$MOCK_LOG"
  assert_output 1
  run grep -E 'docker build context: layer-[0-9]+/[ab]-marker' "$MOCK_LOG"
  assert_success
  assert_line --index 0 'docker build context: layer-1/a-marker'
  assert_line --index 1 'docker build context: layer-2/b-marker'
  forget_calls
  run oshbx "$d" push
  assert_success
  assert_output --partial "push $d -> $(sb_name "$d"):/sandbox/proj"
  run bash -c 'find "$1" -name "*.env" | wc -l | tr -d " "' _ "$OSHBX_STATE_DIR"
  assert_output 1
}

@test "sandbox-lifecycle: The checkout in the sandbox (Where the tree lands): a repository whose directory is named app has its tree at /sandbox/app" {
  local d="$BATS_TEST_TMPDIR/app"
  project app a
  run oshbx "$d" push
  assert_success
  assert_file_exists "$OSHBX_TEST_ROOT/app/a"
  assert_output --partial "-> $(sb_name "$d"):/sandbox/app"
  assert_equal /sandbox/app "$(state_of "$d" target)"
}

@test "sandbox-lifecycle: The state file (Written at creation): a sandbox oshbx creates has its state file from the start, empty until the first push" {
  local d="$BATS_TEST_TMPDIR/proj" name
  ready proj
  name="$(sb_name "$d")"
  rm "$OSHBX_TEST_SBOX/$name" "$OSHBX_STATE_DIR/$name.env"
  run oshbx "$d" rebuild
  assert_success
  assert_equal "dir=$(readlink -f -- "$d")
target=/sandbox/proj
branch=
host_head=
base_tree=" "$(cat "$OSHBX_STATE_DIR/$name.env")"
  run grep -n -E '^openshell sandbox (create|exec .* oshbx marker)' "$MOCK_LOG"
  assert_output --regexp $'^[0-9]+:openshell sandbox create .*\n[0-9]+:openshell sandbox exec .* oshbx marker '
}

@test "sandbox-lifecycle: Creation (A profile without a provider): oshbx stops before creating the sandbox and says to run oshbx setup" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  rm "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  rm "$OSHBX_TEST_SBOX/provider-one"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'provider one not found'
  assert_output --partial "run 'oshbx setup'"
  assert_not_called 'openshell sandbox create'
}

@test "sandbox-lifecycle: Creation (The annotation): oshbx ls names the repository of a sandbox from its annotation" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  rm "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  run oshbx "$d" rebuild
  assert_success
  run grep -F -- "--annotation oshbx-repo=$d" "$MOCK_LOG"
  assert_success
  local name
  name="$(sb_name "$d")"
  export MOCK_SANDBOX_LIST="{\"sandboxes\":[{\"name\":\"$name\",\"annotations\":{\"oshbx-repo\":\"$d\"}}]}"
  run oshbx "$BATS_TEST_TMPDIR" ls
  assert_success
  assert_line "$(printf '%s\t%s\t' "$(sb_name "$d")" "$d")"
}

@test "sandbox-lifecycle: Creation (No plugin that mounts): the call goes without a configuration of the driver, and the checkout of the project is a plain directory of the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  run oshbx "$d" rebuild
  assert_success
  assert_file_matches "$MOCK_LOG" "^openshell sandbox create --detach --from oshbx-sandbox --provider one --provider two --policy \\S+ --name $(sb_name "$d") "
  assert_not_called '^docker volume'
  run oshbx "$d" push
  assert_success
  assert_file_exists "$OSHBX_TEST_ROOT/proj/a"
  assert_equal '' "$(mounts)"
}

@test "sandbox-lifecycle: Creation (The saved state is back): a sandbox oshbx creates holds its saved state, and the layout marker follows" {
  local d="$BATS_TEST_TMPDIR/proj" n
  ready proj a
  printf 'persist /sandbox/.local/share/mine\n' | conf_plugin mine
  oshbx "$d" push
  mkdir -p -- "$OSHBX_TEST_ROOT/.local/share/mine"
  echo "a session" >"$OSHBX_TEST_ROOT/.local/share/mine/notes"
  oshbx "$d" pull
  n="$(sb_name "$d")"
  assert_file_exists "$OSHBX_STATE_DIR/$n.state/sandbox/.local/share/mine.tzst"
  rm -- "$OSHBX_TEST_SBOX/$n"
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial "sandbox create: $n"
  assert_file_contains "$OSHBX_TEST_ROOT/.local/share/mine/notes" 'a session'
  awk '/^openshell sandbox upload [^[:space:]]+ [^[:space:]]+ \/sandbox\/\.oshbx-sync /{p = 1} / oshbx marker /{exit !p}' "$MOCK_LOG"
}

@test "sandbox-lifecycle: A failed creation leaves nothing to stop (Creation fails): oshbx stops with the error and makes no call to stop the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  rm "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  export MOCK_SANDBOX_CREATE_FAIL=1
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'Error: mock openshell: cannot create the sandbox'
  run grep -q '^openshell sandbox create' "$MOCK_LOG"
  assert_success
  assert_not_called 'openshell sandbox stop'
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-lifecycle: A failed creation leaves nothing to stop (A signal during the creation): the sandbox is deleted, and none of it is left" {
  local d="$BATS_TEST_TMPDIR/proj" n log="$BATS_TEST_TMPDIR/session.log" i sig pid rc
  ready proj
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  n="$(sb_name "$d")"
  export MOCK_SANDBOX_CREATE_WAIT=1
  for sig in TERM INT; do
    rm -f -- "$OSHBX_TEST_SBOX/$n"
    forget_calls
    oshbx_background "$d" "$log"
    pid=$!
    for ((i = 0; i < 100; i++)); do
      grep -q '^openshell sandbox create' "$MOCK_LOG" && break
      sleep 0.1
    done
    run grep '^openshell sandbox create' "$MOCK_LOG"
    assert_success
    kill -s "$sig" "$pid"
    rc=0
    wait "$pid" || rc=$?
    assert_equal 1 "$rc"
    sleep 3
    assert_not_exists "$OSHBX_TEST_SBOX/$n"
    assert_file_contains "$MOCK_LOG" "^openshell sandbox delete $n$"
    assert_not_called 'openshell sandbox stop'
  done
  unset MOCK_SANDBOX_CREATE_WAIT
  forget_calls
  run oshbx "$d"
  assert_success
  assert_file_exists "$OSHBX_TEST_SBOX/$n"
  assert_file_exists "$OSHBX_TEST_SBOX/$n.annotations"
}

@test "sandbox-lifecycle: Start (In Error): oshbx stops the sandbox before it starts it" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  forget_calls
  touch "$OSHBX_TEST_SBOX/$(sb_name "$d").error"
  run oshbx "$d" pull
  assert_success
  run awk '/^openshell sandbox stop/ && !s {s = NR} /^openshell sandbox start/ && !t {t = NR}
    END{exit !(s && t && s < t)}' "$MOCK_LOG"
  assert_success
}

@test "sandbox-lifecycle: Start (It does not start): oshbx prints that the sandbox does not start, with what OpenShell said" {
  local d="$BATS_TEST_TMPDIR/proj" state
  project proj a
  state="$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
  export MOCK_SANDBOX_START_FAIL='the runtime is not installed'
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "sandbox $(sb_name "$d") does not start"
  assert_output --partial 'the runtime is not installed'
  assert_equal "$state" "$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
}

@test "sandbox-lifecycle: The runtime directory of a sandbox (The directory is gone): oshbx makes it before the start, and the sandbox starts" {
  local d="$BATS_TEST_TMPDIR/proj" n
  mkdir -p -- "$XDG_RUNTIME_DIR/os-s"
  ready proj a
  n="$(sb_name "$d")"
  oshbx "$d" push
  rm -rf -- "$XDG_RUNTIME_DIR/os-s/s"
  touch "$OSHBX_TEST_SBOX/$n.stopped"
  export MOCK_SANDBOX_RUNTIME_DIR=1
  run oshbx "$d" pull
  assert_success
  assert_dir_exists "$XDG_RUNTIME_DIR/os-s/s/$(cat "$OSHBX_TEST_SBOX/$n.id")"
}

@test "sandbox-lifecycle: The runtime directory of a sandbox (OpenShell keeps no runtime state there): oshbx makes nothing" {
  local d="$BATS_TEST_TMPDIR/proj" n
  ready proj a
  n="$(sb_name "$d")"
  oshbx "$d" push
  touch "$OSHBX_TEST_SBOX/$n.stopped"
  export MOCK_SANDBOX_RUNTIME_DIR=1
  run oshbx "$d" pull
  assert_success
  run ls -A "$XDG_RUNTIME_DIR"
  assert_output ''
}

@test "sandbox-lifecycle: The runtime directory of a sandbox (The directory exists): oshbx changes nothing in it" {
  local d="$BATS_TEST_TMPDIR/proj" n dir
  mkdir -p -- "$XDG_RUNTIME_DIR/os-s"
  ready proj a
  n="$(sb_name "$d")"
  oshbx "$d" push
  dir="$XDG_RUNTIME_DIR/os-s/s/$(cat "$OSHBX_TEST_SBOX/$n.id")"
  echo kept >"$dir/supervisor"
  chmod 0700 "$dir"
  touch "$OSHBX_TEST_SBOX/$n.stopped"
  export MOCK_SANDBOX_RUNTIME_DIR=1
  run oshbx "$d" pull
  assert_success
  assert_equal kept "$(cat "$dir/supervisor")"
  assert_equal 700 "$(file_mode "$dir")"
}

@test "sandbox-lifecycle: The layout marker (A stale marker): the sandbox is pulled and replaced" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  printf 'a\n' >"$d/a"
  git -C "$d" add a
  git -C "$d" commit -qm a
  oshbx "$d" push
  echo agent >>"$(sb "$d")/a"
  echo stale >"$OSHBX_TEST_ROOT/.oshbx-layout"
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial 'replacing'
  run awk '/^openshell sandbox download/{p = NR} /^openshell sandbox delete/{x = NR} END{exit !(p && x && p < x)}' \
    "$MOCK_LOG"
  assert_success
  assert_file_contains "$d/a" agent
  assert_equal "$(cat "$OSHBX_TEST_ROOT/.oshbx-layout" | cut -d' ' -f1)" layers-1
}

@test "sandbox-lifecycle: The layout marker (A matching marker): the sandbox is kept" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  assert_output --partial 'sandbox create'
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial 'sandbox exists'
  refute_output --partial 'replacing'
  assert_not_called 'openshell sandbox delete'
  assert_not_called 'openshell sandbox create'
  assert_not_called '^docker build --'
}

@test "sandbox-lifecycle: The layout marker (A marker that cannot be read): oshbx stops, and nothing is pulled or replaced" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  export MOCK_EXEC_FAIL=marker-read
  forget_calls
  run oshbx "$d"
  assert_failure
  assert_output --partial "cannot read the layout marker of $(sb_name "$d") (is it running?)"
  assert_not_called 'openshell sandbox download'
  assert_not_called 'openshell sandbox delete'
  assert_not_called 'openshell sandbox create'
}

@test "sandbox-lifecycle: The checkout stays where it is (A move): the next pull says the checkout is gone, and the next push puts the tree at its path again" {
  local d="$BATS_TEST_TMPDIR/proj" n
  ready proj a
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  declared_store
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  assert_not_called 'openshell sandbox create .*--driver-config-json'
  n="$(sb_name "$d")"
  # The agent can move the checkout and remove an extra checkout, since both are plain directories.
  mv -- "$(sb "$d")" "$OSHBX_TEST_ROOT/moved"
  rm -rf -- "$OSHBX_TEST_ROOT/mine-one"
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial "ERROR: $n:/sandbox/proj is gone: its unsynced changes are lost"
  assert_output --partial "ERROR: $n:/sandbox/mine-one is gone: its unsynced changes are lost"
  assert_file_exists "$(sb "$d")/a"
  assert_file_exists "$OSHBX_TEST_ROOT/mine-one/s.md"
  rm -rf -- "$(sb "$d")" "$OSHBX_TEST_ROOT/mine-one"
  forget_calls
  run oshbx "$d" pull
  assert_success
  assert_output --partial "ERROR: $n:/sandbox/proj is gone: its unsynced changes are lost"
  assert_output --partial "ERROR: $n:/sandbox/mine-one is gone: its unsynced changes are lost"
  run oshbx "$d" push
  assert_success
  assert_file_exists "$(sb "$d")/a"
  assert_file_exists "$OSHBX_TEST_ROOT/mine-one/s.md"
}

@test "sandbox-lifecycle: The checkout stays where it is (A link at its path): the next pull reports the checkout as gone, and the next push clears the link and puts the tree there" {
  local d="$BATS_TEST_TMPDIR/proj" n elsewhere="$OSHBX_TEST_ROOT/elsewhere"
  ready proj a
  oshbx "$d" push
  n="$(sb_name "$d")"
  mkdir -p -- "$elsewhere"
  echo keep >"$elsewhere/keep"
  rm -rf -- "$(sb "$d")"
  ln -s /sandbox/elsewhere "$(sb "$d")"
  run oshbx "$d" pull
  assert_success
  assert_output --partial "ERROR: $n:/sandbox/proj is gone: its unsynced changes are lost"
  run oshbx "$d" push
  assert_success
  run readlink "$(sb "$d")"
  assert_failure
  assert_file_exists "$(sb "$d")/a"
  assert_file_exists "$elsewhere/keep"
  # The same with a link at the .git of the checkout.
  rm -rf -- "$(sb "$d")/.git"
  ln -s /sandbox/elsewhere "$(sb "$d")/.git"
  run oshbx "$d" pull
  assert_success
  assert_output --partial "ERROR: $n:/sandbox/proj is gone: its unsynced changes are lost"
  run oshbx "$d" push
  assert_success
  run readlink "$(sb "$d")/.git"
  assert_failure
  assert_dir_exists "$(sb "$d")/.git"
  assert_file_exists "$(sb "$d")/a"
  assert_file_exists "$elsewhere/keep"
}

@test "sandbox-lifecycle: The checkout stays where it is (A synced directory that appears): the next session sends that checkout in, and the sandbox isn't replaced" {
  local d="$BATS_TEST_TMPDIR/proj" n
  ready proj a
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  n="$(sb_name "$d")"
  assert_not_exists "$OSHBX_TEST_ROOT/mine-one"
  declared_store
  forget_calls
  run oshbx "$d"
  assert_success
  refute_output --partial 'replacing'
  assert_not_called 'openshell sandbox delete'
  assert_file_contains "$OSHBX_TEST_ROOT/mine-one/s.md" spec
  assert_file_exists "$OSHBX_STATE_DIR/$n.mine-one.env"
  forget_calls
  run oshbx "$d"
  assert_success
  refute_output --partial 'replacing'
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-lifecycle: The checkout stays where it is (A session that joins): it goes on, since a session that joins never replaces the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  stub_harness b
  harness_binary a 'true'
  harness_binary b 'true'
  run oshbx "$d" a
  assert_success
  assert_not_exists "$OSHBX_TEST_ROOT/mine-one"
  declared_store
  forget_calls
  exec 9>"$OSHBX_STATE_DIR/$(sb_name "$d").a.1.lock"
  flock 9
  run oshbx "$d" b
  exec 9>&-
  assert_success
  assert_output --partial 'joining the session of a'
  refute_output --partial 'replacing'
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-lifecycle: The checkout stays where it is (A synced directory that is no longer declared): its directory stays in the sandbox, and oshbx doesn't sync it any more, nor when the hook fails" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  harness_binary a 'true'
  declared_store
  run oshbx "$d"
  assert_success
  assert_file_exists "$OSHBX_TEST_ROOT/mine-one/s.md"
  write_plugin mine <<'PLUGIN'
mine_checkouts() { return 0; }
PLUGIN
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial 'sandbox exists'
  refute_output --partial 'replacing'
  assert_not_called 'openshell sandbox delete'
  assert_file_exists "$OSHBX_TEST_ROOT/mine-one/s.md"
  assert_not_called '^openshell sandbox upload .* /sandbox '
  write_plugin mine <<'PLUGIN'
mine_checkouts() { return 1; }
PLUGIN
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial 'the checkouts hook of plugin mine failed'
  refute_output --partial 'replacing'
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-lifecycle: The checkout stays where it is (A pull or a stop): neither runs the hooks, so neither replaces the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  harness_binary a 'true'
  store_plugin
  run oshbx "$d"
  touch "$DECLARE"
  forget_calls
  run oshbx "$d" pull
  assert_success
  assert_not_called '^openshell sandbox upload'
  run oshbx "$d" stop
  assert_success
  refute_output --partial 'replacing'
  assert_not_called 'openshell sandbox delete'
  assert_not_called 'openshell sandbox create'
}

@test "sandbox-lifecycle: Not replaced with unsynced work (Unsynced work): nothing is deleted, and oshbx names the two ways out" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  printf 'a\n' >"$d/a"
  git -C "$d" add a
  git -C "$d" commit -qm a
  oshbx "$d" push
  echo agent >>"$(sb "$d")/a"
  echo stale >"$OSHBX_TEST_ROOT/.oshbx-layout"
  export MOCK_EXEC_FAIL=unsynced
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'holds unsynced work or is unreadable: nothing was deleted.'
  assert_output --partial "Run 'oshbx pull $d'"
  assert_output --partial "oshbx discard $d"
  assert_not_called 'openshell sandbox delete'
  export MOCK_SANDBOX_GET_FAIL='cannot read'
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'cannot read sandbox'
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-lifecycle: Not replaced with unsynced work (Nothing to lose): a sandbox that does not start and holds no unsynced work is replaced" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  run oshbx "$d" rebuild
  assert_success
  export MOCK_SANDBOX_START_FAIL=boom
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial 'sandbox does not start: replacing'
  run grep -c '^openshell sandbox delete' "$MOCK_LOG"
  assert_output 2
}

@test "sandbox-lifecycle: Not replaced with unsynced work (An extra checkout that cannot be read): nothing is deleted, and oshbx names that checkout and the two ways out" {
  local d="$BATS_TEST_TMPDIR/proj" n st
  ready proj a
  store_plugin
  : >"$DECLARE"
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  n="$(sb_name "$d")"
  st="$OSHBX_STATE_DIR/$n.p-s.env"
  assert_file_exists "$st"
  printf 'dir=%s\ntarget=/sandbox/proj\nbranch=\nhost_head=\nbase_tree=\n' "$(readlink -f -- "$d")" >"$OSHBX_STATE_DIR/$n.env"
  export MOCK_EXEC_FAIL=unsynced
  forget_calls
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "the checkout of ${n}.p-s.env in ${n} holds unsynced work or is unreadable: nothing was deleted."
  assert_output --partial "Run 'oshbx pull $d'"
  assert_output --partial "'oshbx discard $d' to drop the work"
  assert_not_called 'openshell sandbox delete'
  assert_file_exists "$st"
}

@test "sandbox-lifecycle: Not replaced with unsynced work (A stash): nothing is deleted, and the message names the stash" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  oshbx "$d" push
  echo agent >>"$(sb "$d")/a"
  git -C "$(sb "$d")" stash -q
  echo stale >"$OSHBX_TEST_ROOT/.oshbx-layout"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'holds unsynced work or is unreadable: nothing was deleted.'
  assert_output --partial 'stash@{0}'
  assert_output --partial "'oshbx pull' doesn't bring"
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-lifecycle: Not replaced with unsynced work (A branch not merged): nothing is deleted, and the message names the branch" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  oshbx "$d" push
  git -C "$(sb "$d")" checkout -qb feature
  echo agent >>"$(sb "$d")/a"
  git -C "$(sb "$d")" commit -qam "agent: a"
  git -C "$(sb "$d")" checkout -q main
  echo stale >"$OSHBX_TEST_ROOT/.oshbx-layout"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'holds unsynced work or is unreadable: nothing was deleted.'
  assert_output --partial 'feature'
  assert_output --partial "'oshbx pull' doesn't bring"
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-lifecycle: The ways out when the sandbox doesn't start (It doesn't start): nothing is deleted, and the message gives diagnose and discard, not pull" {
  local d="$BATS_TEST_TMPDIR/proj" n
  ready proj a
  n="$(sb_name "$d")"
  oshbx "$d" push
  echo agent >>"$(sb "$d")/a"
  export MOCK_SANDBOX_START_FAIL=boom
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "$n does not start: its work can't be read and nothing was deleted."
  assert_output --partial "Run 'oshbx diagnose'"
  assert_output --partial "oshbx discard $d"
  refute_output --partial 'oshbx pull'
  assert_not_called 'openshell sandbox delete'
  assert_file_exists "$OSHBX_TEST_SBOX/$n" "$OSHBX_STATE_DIR/$n.env"
}

@test "sandbox-lifecycle: A pull before a replacement (The pull fails): the sandbox is not replaced" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  printf 'a\n' >"$d/a"
  git -C "$d" add a
  git -C "$d" commit -qm a
  oshbx "$d" push
  echo agent >>"$(sb "$d")/a"
  echo stale >"$OSHBX_TEST_ROOT/.oshbx-layout"
  export MOCK_EXEC_FAIL=snap
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'not replacing'
  assert_output --partial '(step: snap)'
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-lifecycle: An unknown sandbox is left alone (A push): nothing is pushed into a sandbox without a state file, and its checkout stays as it is" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  rm "$OSHBX_STATE_DIR/$(sb_name "$d").env"
  echo "someone else's" >"$(sb "$d")/a"
  forget_calls
  run oshbx "$d" push
  assert_failure
  assert_output --partial 'exists, but oshbx has no state file for it: nothing was pushed into it'
  assert_not_called 'openshell sandbox exec'
  assert_file_contains "$(sb "$d")/a" "someone else's"
}

@test "sandbox-lifecycle: An unknown sandbox is left alone (A pull): oshbx refuses it and names oshbx discard" {
  local d="$BATS_TEST_TMPDIR/proj"
  git init -q -b main "$d"
  git -C "$d" commit -q --allow-empty -m init
  touch "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'has no state file for it: nothing was pulled from it'
  assert_output --partial "oshbx discard $d"
  assert_not_called 'openshell sandbox download'
}

@test "sandbox-lifecycle: An unknown sandbox is left alone (A push while it cannot be read): oshbx names that, and does not call the sandbox unknown" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  rm "$OSHBX_STATE_DIR/$(sb_name "$d").env"
  export MOCK_SANDBOX_GET_FAIL=boom
  run oshbx "$d" push
  assert_failure
  assert_output --partial 'cannot read sandbox'
  refute_output --partial 'has no state file'
}

@test "sandbox-lifecycle: An unknown sandbox is left alone (No sandbox at all): a pull without a state file and no sandbox says there is nothing to pull" {
  local d="$BATS_TEST_TMPDIR/proj"
  git init -q -b main "$d"
  git -C "$d" commit -q --allow-empty -m init
  run oshbx "$d" pull
  assert_success
  assert_output --partial "nothing to pull (no state file for $(sb_name "$d"))"
}

@test "sandbox-lifecycle: Stopping an unknown sandbox loses nothing (Stop without a state file): the sandbox is stopped and no pull is made" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  name="$(sb_name "$d")"
  rm "$OSHBX_STATE_DIR/$name.env" "$OSHBX_TEST_SBOX/$name.stopped"
  run oshbx "$d" stop
  assert_success
  assert_output --partial "not pulled (no state file for $name)"
  refute_output --partial 'has no state file'
  assert_file_exists "$OSHBX_TEST_SBOX/$name.stopped"
  assert_not_called 'openshell sandbox download'
}

@test "sandbox-lifecycle: Stop at the end (A failed pull): the sandbox is stopped at the end of a pull that failed" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  gone_checkout_state "$d"
  forget_calls
  run oshbx "$d" pull
  assert_failure
  run grep -c '^openshell sandbox stop' "$MOCK_LOG"
  assert_output 1
  run oshbx "$d" stop
  assert_failure
  assert_output --partial 'not stopping'
  run grep -c '^openshell sandbox stop' "$MOCK_LOG"
  assert_output 1
}

@test "sandbox-lifecycle: Stop at the end (It cannot be stopped): oshbx prints a warning with openshell sandbox stop <name>" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  name="$(sb_name "$d")"
  export MOCK_SANDBOX_STOP_FAIL=1
  run oshbx "$d" pull
  assert_success
  assert_output --partial "WARNING: $name is not stopped: run 'openshell sandbox stop $name'"
}

@test "sandbox-lifecycle: Discard keeps a copy first (What's kept): a ref holds the tree, and the state files, the conflict records and the extra checkouts are gone" {
  local d="$BATS_TEST_TMPDIR/proj" name ref
  project proj a
  echo agent >>"$(sb "$d")/a"
  name="$(sb_name "$d")"
  printf 'pulling=1\n' >"$OSHBX_STATE_DIR/$name.conflicts"
  printf 'dir=%s/gone\ntarget=/sandbox/mine/a\n' "$BATS_TEST_TMPDIR" >"$OSHBX_STATE_DIR/$name.mine-a.env"
  run oshbx "$d" discard
  assert_success
  assert_output --partial "its tree is kept in refs/oshbx-sync/$name.discarded-"
  assert_output --partial "discarded: the next oshbx starts $name from your working tree"
  assert_equal '' "$(state_of "$d" base_tree)"
  ref="$(git -C "$d" for-each-ref --format='%(refname)' "refs/oshbx-sync/$name.discarded-*")"
  assert_equal "$(printf 'a\nagent')" "$(git -C "$d" show "$ref:a")"
  assert_file_not_contains "$d/a" agent
  assert_not_exists "$OSHBX_STATE_DIR/$name.conflicts"
  assert_not_exists "$OSHBX_STATE_DIR/$name.mine-a.env"
}

@test "sandbox-lifecycle: Discard keeps the commits (The commits of the sandbox): the ref is a commit whose parent is the last commit of the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" name head ref
  project proj a
  echo agent >>"$(sb "$d")/a"
  git -C "$(sb "$d")" commit -qam "agent: a"
  head="$(git -C "$(sb "$d")" rev-parse HEAD)"
  echo more >>"$(sb "$d")/a"
  name="$(sb_name "$d")"
  run oshbx "$d" discard
  assert_success
  ref="$(git -C "$d" for-each-ref --format='%(refname)' "refs/oshbx-sync/$name.discarded-*")"
  assert_equal 'commit' "$(git -C "$d" cat-file -t "$ref")"
  assert_equal "$head" "$(git -C "$d" rev-parse "$ref^")"
  assert_equal 'agent: a' "$(git -C "$d" log -1 --format=%s "$ref^")"
  assert_equal "$(printf 'a\nagent\nmore')" "$(git -C "$d" show "$ref:a")"
}

@test "sandbox-lifecycle: Discard keeps a copy first (No push): nothing is kept, and oshbx says the next session starts it from the working tree" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  name="$(sb_name "$d")"
  echo agent >>"$(sb "$d")/a"
  run oshbx "$d" discard
  assert_success
  run oshbx "$d" discard
  assert_success
  refute_output --partial 'cannot be read'
  refute_output --partial 'is kept in'
  assert_output --partial "discarded: the next oshbx starts $name from your working tree"
  run git -C "$d" for-each-ref --format='%(refname)' "refs/oshbx-sync/$name.discarded-*"
  assert_success
  assert_equal 1 "${#lines[@]}"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
}

@test "sandbox-lifecycle: Discard keeps a copy first (The saved state): the saved state stays, with what the sandbox held" {
  local d="$BATS_TEST_TMPDIR/proj" name
  ready proj a
  printf 'persist /sandbox/.local/share/mine\n' | conf_plugin mine
  oshbx "$d" push
  name="$(sb_name "$d")"
  mkdir -p -- "$OSHBX_TEST_ROOT/.local/share/mine"
  echo "a session" >"$OSHBX_TEST_ROOT/.local/share/mine/notes"
  oshbx "$d" pull
  assert_file_exists "$OSHBX_STATE_DIR/$name.state/sandbox/.local/share/mine.tzst"
  echo later >"$OSHBX_TEST_ROOT/.local/share/mine/notes"
  run oshbx "$d" discard
  assert_success
  refute_output --partial 'saved state'
  assert_equal later "$(saved "$OSHBX_STATE_DIR/$name.state/sandbox/.local/share/mine.tzst" notes)"
}

@test "sandbox-lifecycle: Discard saves first (A save that fails): one line says the last copy stays, no command is named, and the sandbox is forgotten" {
  local d="$BATS_TEST_TMPDIR/proj" name
  ready proj a
  printf 'persist /sandbox/.local/share/mine\n' | conf_plugin mine
  oshbx "$d" push
  name="$(sb_name "$d")"
  mkdir -p -- "$OSHBX_TEST_ROOT/.local/share/mine"
  echo "a session" >"$OSHBX_TEST_ROOT/.local/share/mine/notes"
  export MOCK_EXEC_FAIL=pack
  run oshbx "$d" discard
  assert_success
  assert_line "WARNING: what $name holds at /sandbox/.local/share/mine is not saved: the last copy stays"
  refute_output --regexp "oshbx (pull|discard|rebuild)"
  assert_line "==> discarded: the next oshbx starts $name from your working tree"
}

@test "sandbox-lifecycle: Discard keeps a copy first (Discard with the state flag): no save runs, every saved directory goes, and oshbx says so" {
  local d="$BATS_TEST_TMPDIR/proj" name
  ready proj a
  printf 'persist /sandbox/.local/share/mine\n' | conf_plugin mine
  oshbx "$d" push
  name="$(sb_name "$d")"
  mkdir -p -- "$OSHBX_TEST_ROOT/.local/share/mine"
  echo "a session" >"$OSHBX_TEST_ROOT/.local/share/mine/notes"
  oshbx "$d" pull
  assert_file_exists "$OSHBX_STATE_DIR/$name.state/sandbox/.local/share/mine.tzst"
  forget_calls
  run oshbx "$d" discard --state
  assert_success
  assert_line "==> removed the saved state of $name: $OSHBX_STATE_DIR/$name.state"
  assert_line "==> discarded: the next oshbx starts $name from your working tree"
  assert_not_exists "$OSHBX_STATE_DIR/$name.state"
  assert_not_called 'oshbx pack'
}

@test "sandbox-lifecycle: Discard of a sandbox that no longer exists (Gone): oshbx says there was nothing left to keep, removes its state file, and names the saved state that stays" {
  local d="$BATS_TEST_TMPDIR/proj" name copy
  project proj a
  use_bundled plugin docker
  name="$(sb_name "$d")"
  rm "$OSHBX_TEST_SBOX/$name"
  saved_state proj
  copy="$(archive_of proj)"
  forget_calls
  run oshbx "$d" discard
  assert_success
  assert_output --partial 'is gone: there was nothing left to keep'
  assert_not_exists "$OSHBX_STATE_DIR/$name.env"
  assert_output --partial "NOTE: the saved state of $name stays in $OSHBX_STATE_DIR/$name.state: oshbx prune --state removes it, or oshbx discard --state $d"
  assert_equal 'a session' "$(saved "$copy" notes)"
  assert_not_called 'docker volume rm'
}

@test "sandbox-lifecycle: Discard of a sandbox that no longer exists (Gone, with the state flag): oshbx removes the state file and every saved directory, and says so" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  use_bundled plugin docker
  name="$(sb_name "$d")"
  rm "$OSHBX_TEST_SBOX/$name"
  saved_state proj
  forget_calls
  run oshbx "$d" discard --state
  assert_success
  assert_output --partial 'is gone: there was nothing left to keep'
  assert_not_exists "$OSHBX_STATE_DIR/$name.env"
  assert_not_exists "$OSHBX_STATE_DIR/$name.state"
  assert_line "==> removed the saved state of $name: $OSHBX_STATE_DIR/$name.state"
}

@test "sandbox-lifecycle: Discard keeps the whole tree of an unknown sandbox (Then oshbx makes it anew): the tree was kept under a ref, and oshbx creates the sandbox from the working tree" {
  local d="$BATS_TEST_TMPDIR/proj" name ref
  ready proj
  name="$(sb_name "$d")"
  rm "$OSHBX_STATE_DIR/$name.env"
  git init -q -b main "$(sb "$d")"
  printf 'theirs\n' >"$(sb "$d")/a"
  git -C "$(sb "$d")" add a
  git -C "$(sb "$d")" commit -qm theirs
  run oshbx "$d" discard
  assert_success
  assert_output --partial "its tree is kept in refs/oshbx-sync/$name.discarded-"
  ref="$(git -C "$d" for-each-ref --format='%(refname)' "refs/oshbx-sync/$name.discarded-*")"
  assert_equal theirs "$(git -C "$d" show "$ref:a")"
  assert_equal '' "$(state_of "$d" base_tree)"
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial 'replacing'
  run grep -c '^openshell sandbox delete' "$MOCK_LOG"
  assert_output 1
}

@test "sandbox-lifecycle: Discard keeps the whole tree of an unknown sandbox (In the SHA-256 object format): the tree is kept under a ref, compared with the empty tree of that form" {
  local d="$BATS_TEST_TMPDIR/proj" name ref
  git init -q -b main --object-format=sha256 "$d"
  git -C "$d" commit -q --allow-empty -m init
  made_sandbox "$d"
  name="$(sb_name "$d")"
  rm "$OSHBX_STATE_DIR/$name.env"
  git init -q -b main --object-format=sha256 "$(sb "$d")"
  printf 'theirs\n' >"$(sb "$d")/a"
  git -C "$(sb "$d")" add a
  git -C "$(sb "$d")" commit -qm theirs
  run oshbx "$d" discard
  assert_success
  assert_output --partial "its tree is kept in refs/oshbx-sync/$name.discarded-"
  ref="$(git -C "$d" for-each-ref --format='%(refname)' "refs/oshbx-sync/$name.discarded-*")"
  assert_matches "$(git -C "$d" rev-parse "$ref")" '^[0-9a-f]{64}$'
  assert_equal theirs "$(git -C "$d" show "$ref:a")"
  run calls '^openshell sandbox exec .* oshbx snap /sandbox/proj [0-9a-f]{64} [0-9a-f]{64}  sha256$'
  assert_success
}

@test "sandbox-lifecycle: Discard keeps what can be read (A base tree that is no tree id): the tree the sandbox holds is kept under a ref" {
  local d="$BATS_TEST_TMPDIR/proj" name ref
  project proj a
  name="$(sb_name "$d")"
  sed_i 's/^base_tree=.*/base_tree=not-a-tree-id/' "$OSHBX_STATE_DIR/$name.env"
  echo agent >>"$(sb "$d")/a"
  run oshbx "$d" discard
  assert_success
  assert_output --partial "its tree is kept in refs/oshbx-sync/$name.discarded-"
  ref="$(git -C "$d" for-each-ref --format='%(refname)' "refs/oshbx-sync/$name.discarded-*")"
  assert_equal "$(printf 'a\nagent')" "$(git -C "$d" show "$ref:a")"
}

@test "sandbox-lifecycle: Discard keeps what can be read (The tree of the last sync is gone from the sandbox): oshbx discard keeps its whole tree under a ref" {
  local d="$BATS_TEST_TMPDIR/proj" name ref
  project proj a
  name="$(sb_name "$d")"
  echo uncommitted >>"$d/a"
  oshbx "$d" push
  echo agent >>"$(sb "$d")/a"
  git -C "$(sb "$d")" update-ref -d refs/oshbx-sync/base
  git -C "$(sb "$d")" gc --prune=now
  run oshbx "$d" discard
  assert_success
  assert_output --partial "its tree is kept in refs/oshbx-sync/$name.discarded-"
  refute_output --partial 'it is not kept'
  ref="$(git -C "$d" for-each-ref --format='%(refname)' "refs/oshbx-sync/$name.discarded-*")"
  assert_equal "$(printf 'a\nuncommitted\nagent')" "$(git -C "$d" show "$ref:a")"
}

@test "sandbox-lifecycle: Discard keeps what can be read (An extra checkout whose host checkout is gone): that checkout is named as not kept, and the sandbox's own state file is dealt with as usual" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  name="$(sb_name "$d")"
  gone_checkout_state "$d"
  run oshbx "$d" discard
  assert_success
  assert_output --partial 'mine-a.env: its tree is unreadable'
  assert_not_exists "$OSHBX_STATE_DIR/$name.mine-a.env"
  assert_equal '' "$(state_of "$d" base_tree)"
}

@test "sandbox-lifecycle: A discard that cannot start the sandbox (It does not start): oshbx warns that its work is dropped, and the sandbox is forgotten" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  name="$(sb_name "$d")"
  echo agent >>"$(sb "$d")/a"
  export MOCK_SANDBOX_START_FAIL=1
  run oshbx "$d" discard
  assert_success
  assert_output --partial "WARNING: $name does not start: its work is dropped"
  assert_output --partial "discarded: the next oshbx starts $name from your working tree"
  assert_equal '' "$(state_of "$d" base_tree)"
  run git -C "$d" for-each-ref --format='%(refname)' "refs/oshbx-sync/$name.discarded-*"
  assert_success
  assert_output ''
}

@test "sandbox-lifecycle: Halt (Unused sandboxes): three oshbx sandboxes up, none with a session: all three are stopped" {
  mkdir -p -- "$OSHBX_STATE_DIR"
  export MOCK_SANDBOX_LIST='{"sandboxes":[
  {"name":"a","annotations":{"oshbx-repo":"/a"},"phase":"Ready"},
  {"name":"b","annotations":{"oshbx-repo":"/b"},"phase":"Error"},
  {"name":"c","annotations":{"oshbx-repo":"/c"},"phase":"Stopped"},
  {"name":"d","annotations":{},"phase":"Ready"}]}'
  run oshbx "$BATS_TEST_TMPDIR" halt
  assert_success
  assert_line '==> sandbox stop: a'
  assert_line '==> sandbox stop: b'
  run grep '^openshell sandbox stop' "$MOCK_LOG"
  assert_equal "$(printf 'openshell sandbox stop a\nopenshell sandbox stop b')" "$output"
}

@test "sandbox-lifecycle: Halt (One with a session): that one is left running and the others are stopped" {
  mkdir -p -- "$OSHBX_STATE_DIR"
  exec 9>"$OSHBX_STATE_DIR/e.claude.1.lock"
  flock 9
  export MOCK_SANDBOX_LIST='{"sandboxes":[
  {"name":"a","annotations":{"oshbx-repo":"/a"},"phase":"Ready"},
  {"name":"e","annotations":{"oshbx-repo":"/e"},"phase":"Ready"}]}'
  run oshbx "$BATS_TEST_TMPDIR" halt
  exec 9>&-
  assert_success
  assert_line '==> sandbox stop: a'
  run grep '^openshell sandbox stop' "$MOCK_LOG"
  assert_output 'openshell sandbox stop a'
}

@test "sandbox-lifecycle: Halt (A sandbox being synced): one with its sync lock held by a running command is left alone" {
  mkdir -p -- "$OSHBX_STATE_DIR"
  exec 7>"$OSHBX_STATE_DIR/f.sync.lock"
  flock 7
  export MOCK_SANDBOX_LIST='{"sandboxes":[
  {"name":"a","annotations":{"oshbx-repo":"/a"},"phase":"Ready"},
  {"name":"f","annotations":{"oshbx-repo":"/f"},"phase":"Ready"}]}'
  run oshbx "$BATS_TEST_TMPDIR" halt
  exec 7>&-
  assert_success
  assert_equal 1 "$(grep -c '^openshell sandbox stop' "$MOCK_LOG")"
  run grep '^openshell sandbox stop' "$MOCK_LOG"
  assert_output 'openshell sandbox stop a'
}

@test "sandbox-lifecycle: Halt (The gateway does not answer): after 30 tries oshbx stops and says that the OpenShell gateway does not answer" {
  mkdir -p -- "$OSHBX_STATE_DIR"
  export MOCK_SANDBOX_LIST_FAIL=1
  harness_binary sleep 'exit 0'
  run oshbx "$BATS_TEST_TMPDIR" halt
  assert_failure
  assert_output --partial 'the OpenShell gateway does not answer'
  assert_equal 31 "$(grep -c '^openshell sandbox list' "$MOCK_LOG")"
}

@test "sandbox-lifecycle: Prune (Nothing to lose): a stopped sandbox whose checkouts are as the last sync left them is deleted with its state" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  name="$(sb_name "$d")"
  listed proj "$d"
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_line "==> sandbox start: $name"
  assert_line "==> pruned: $name ($d)"
  assert_not_exists "$OSHBX_STATE_DIR/$name.env"
  assert_not_exists "$OSHBX_TEST_SBOX/$name"
  assert_file_contains "$MOCK_LOG" "^openshell sandbox exec --no-login-shell $name -- sh -c <text> oshbx unsynced /sandbox/proj$"
}

@test "sandbox-lifecycle: Prune (The saved state): oshbx starts the sandbox, saves the directory a plugin persists, then deletes the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" name copy
  ready proj a
  printf 'persist /sandbox/.local/share/mine\n' | conf_plugin mine
  oshbx "$d" push
  name="$(sb_name "$d")"
  mkdir -p -- "$OSHBX_TEST_ROOT/.local/share/mine"
  echo "a session" >"$OSHBX_TEST_ROOT/.local/share/mine/notes"
  listed proj "$d"
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_line "==> sandbox start: $name"
  assert_line --regexp "^==> saved $name:/sandbox/\\.local/share/mine to $OSHBX_STATE_DIR/$name\\.state/sandbox/\\.local/share/mine\\.tzst \\(.+\\)$"
  assert_equal 'a session' "$(saved "$(archive_of proj)" notes)"
  assert_line "==> pruned: $name ($d)"
  assert_not_exists "$OSHBX_TEST_SBOX/$name"
}

@test "sandbox-lifecycle: Prune (A save that fails): the sandbox stays, and the message gives oshbx pull" {
  local d="$BATS_TEST_TMPDIR/proj" name
  ready proj a
  printf 'persist /sandbox/.local/share/mine\n' | conf_plugin mine
  oshbx "$d" push
  name="$(sb_name "$d")"
  mkdir -p -- "$OSHBX_TEST_ROOT/.local/share/mine"
  echo "a session" >"$OSHBX_TEST_ROOT/.local/share/mine/notes"
  export MOCK_EXEC_FAIL=pack
  listed proj "$d"
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output --partial "WARNING: what $name holds at /sandbox/.local/share/mine is not saved: the last copy stays"
  assert_output --partial "skipped: $name: what the plugins persist in it is not saved, so it stays. Run 'oshbx pull $d' to save it, then prune again"
  assert_not_called 'openshell sandbox delete'
  assert_file_exists "$OSHBX_STATE_DIR/$name.env"
}

@test "sandbox-lifecycle: The saved state that prune removes (Without the state flag): oshbx prune deletes a sandbox that has saved state, which stays and is named" {
  local d="$BATS_TEST_TMPDIR/proj" name notes
  project proj a
  name="$(sb_name "$d")"
  saved_state proj
  notes="$(archive_of proj)"
  listed proj "$d"
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output --partial "==> pruned: $name ($d)"
  assert_output --partial "NOTE: the saved state of $name stays in $OSHBX_STATE_DIR/$name.state: oshbx prune --state removes it"
  assert_equal 'a session' "$(saved "$notes" notes)"
}

@test "sandbox-lifecycle: The saved state that prune removes (With the state flag): oshbx removes the saved state of the sandbox it deletes, and says so" {
  local d="$BATS_TEST_TMPDIR/proj" name notes
  project proj a
  name="$(sb_name "$d")"
  saved_state proj
  notes="$(archive_of proj)"
  listed proj "$d"
  run oshbx "$BATS_TEST_TMPDIR" prune --state
  assert_success
  assert_output --partial "==> pruned: $name ($d)"
  assert_output --partial "==> removed the saved state of $name: $OSHBX_STATE_DIR/$name.state"
  assert_not_exists "$OSHBX_STATE_DIR/$name.state"
}

@test "sandbox-lifecycle: The saved state that prune removes (A sandbox that no longer exists): oshbx removes the saved state of a sandbox OpenShell no longer lists, and says that it forgot the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" name notes
  project proj a
  name="$(sb_name "$d")"
  rm -- "$OSHBX_TEST_SBOX/$name"
  saved_state proj
  notes="$(archive_of proj)"
  export MOCK_SANDBOX_LIST='{"sandboxes":[]}'
  run oshbx "$BATS_TEST_TMPDIR" prune --state
  assert_success
  assert_output --partial "==> forgotten: $name (its sandbox is gone)"
  assert_output --partial "==> removed the saved state of $name: $OSHBX_STATE_DIR/$name.state"
  assert_not_exists "$OSHBX_STATE_DIR/$name.state"
}

@test "sandbox-lifecycle: The saved state that prune removes (A sandbox that stays): with the state flag, the saved state of a sandbox oshbx keeps stays" {
  local d="$BATS_TEST_TMPDIR/proj" name notes
  project proj a
  name="$(sb_name "$d")"
  saved_state proj
  notes="$(archive_of proj)"
  listed proj "$d" Ready
  run oshbx "$BATS_TEST_TMPDIR" prune --state
  assert_success
  assert_output --partial "skipped: $name: it is Ready, not Stopped (oshbx halt stops it)"
  assert_equal 'a session' "$(saved "$notes" notes)"
}

@test "sandbox-lifecycle: Prune (Unsynced work): a sandbox whose checkout differs from its last sync is skipped, and the message names the two ways out" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  name="$(sb_name "$d")"
  echo agent >>"$(sb "$d")/a"
  listed proj "$d"
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output --partial "skipped: $name: it holds unsynced work or cannot be read"
  assert_output --partial "Run 'oshbx pull $d'"
  assert_output --partial "'openshell sandbox delete $name'"
  assert_line '==> nothing to prune'
  assert_not_called 'openshell sandbox delete'
  assert_file_exists "$OSHBX_STATE_DIR/$name.env"
  oshbx "$d" pull
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output --partial "==> pruned: $name ($d)"
}

@test "sandbox-lifecycle: Prune (Unsynced work): a stash keeps the sandbox, and the message names it" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  name="$(sb_name "$d")"
  echo agent >>"$(sb "$d")/a"
  git -C "$(sb "$d")" stash -q
  listed proj "$d"
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output --partial "skipped: $name: it holds unsynced work or cannot be read"
  assert_output --partial 'stash@{0}'
  assert_output --partial "'oshbx pull' doesn't bring"
  assert_not_called 'openshell sandbox delete'
  assert_file_exists "$OSHBX_STATE_DIR/$name.env"
}

@test "sandbox-lifecycle: Prune (Unsynced work): work in an extra checkout keeps the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" name
  ready proj a
  declared_store
  oshbx "$d" push
  name="$(sb_name "$d")"
  echo agent >>"$OSHBX_TEST_ROOT/mine-one/s.md"
  listed proj "$d"
  forget_calls
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output --partial "skipped: $name: it holds unsynced work or cannot be read"
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-lifecycle: Prune (Unsynced work): a stash in an extra checkout keeps the sandbox, and the message names it" {
  local d="$BATS_TEST_TMPDIR/proj" name
  ready proj a
  declared_store
  oshbx "$d" push
  name="$(sb_name "$d")"
  echo agent >>"$OSHBX_TEST_ROOT/mine-one/s.md"
  git -C "$OSHBX_TEST_ROOT/mine-one" stash -q
  listed proj "$d"
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output --partial "skipped: $name: it holds unsynced work or cannot be read"
  assert_output --partial 'stash@{0}'
  assert_output --partial "'oshbx pull' doesn't bring"
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-lifecycle: Prune (Unsynced work): an extra checkout whose state file names no sandbox directory keeps the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" name
  ready proj a
  declared_store
  oshbx "$d" push
  name="$(sb_name "$d")"
  sed_i '/^target=/d' "$OSHBX_STATE_DIR/$name.mine-one.env"
  listed proj "$d"
  forget_calls
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output --partial "skipped: $name: it holds unsynced work or cannot be read"
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-lifecycle: Prune (Nothing was pushed): a sandbox nothing was pushed into is deleted without being started" {
  local d="$BATS_TEST_TMPDIR/proj" name
  made_sandbox "$d"
  name="$(sb_name "$d")"
  listed proj "$d"
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output "==> pruned: $name ($d)"
  assert_not_called 'openshell sandbox start'
  assert_not_called 'openshell sandbox exec'
  assert_not_exists "$OSHBX_STATE_DIR/$name.env"
}

@test "sandbox-lifecycle: Prune (Not stopped): a sandbox in another phase is skipped, and the message names the phase" {
  local name
  name="$(sb_name "$BATS_TEST_TMPDIR/proj")"
  listed proj "$BATS_TEST_TMPDIR/proj" Ready
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output "skipped: $name: it is Ready, not Stopped (oshbx halt stops it)
==> nothing to prune"
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-lifecycle: Prune (A session): a sandbox a session uses is skipped, and the message names the harnesses" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  name="$(sb_name "$d")"
  exec 9>"$OSHBX_STATE_DIR/$name.claude.1.lock"
  flock 9
  listed proj "$d"
  run oshbx "$BATS_TEST_TMPDIR" prune
  exec 9>&-
  assert_success
  assert_output --partial "skipped: $name: a session of claude runs on it"
  assert_not_called 'openshell sandbox delete'
  assert_file_exists "$OSHBX_STATE_DIR/$name.env"
}

@test "sandbox-lifecycle: Prune (Being synced): a sandbox whose sync lock is held is left alone" {
  local d="$BATS_TEST_TMPDIR/proj" name
  made_sandbox "$d"
  name="$(sb_name "$d")"
  exec 7>"$OSHBX_STATE_DIR/$name.sync.lock"
  flock 7
  listed proj "$d"
  run oshbx "$BATS_TEST_TMPDIR" prune
  exec 7>&-
  assert_success
  assert_output --partial "skipped: $name: another oshbx command syncs it"
  assert_not_called 'openshell sandbox delete'
  assert_file_exists "$OSHBX_STATE_DIR/$name.env"
}

@test "sandbox-lifecycle: Prune (An unknown sandbox): a sandbox without a state file is skipped, and the message names the two ways out" {
  local d="$BATS_TEST_TMPDIR/proj" name
  name="$(sb_name "$d")"
  touch "$OSHBX_TEST_SBOX/$name"
  listed proj "$d"
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output --partial "skipped: $name: oshbx has no state file for it"
  assert_output --partial "'oshbx discard $d'"
  assert_output --partial "'openshell sandbox delete $name'"
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-lifecycle: Prune (It does not start): a sandbox that does not start is skipped, and the message says to delete it by hand" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  name="$(sb_name "$d")"
  export MOCK_SANDBOX_START_FAIL=1
  listed proj "$d"
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output --partial "skipped: $name: it does not start"
  assert_output --partial "'openshell sandbox delete $name'"
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-lifecycle: Prune forgets a sandbox that no longer exists (A sandbox that no longer exists): the state of a sandbox OpenShell no longer lists is removed, oshbx says so, and its saved state stays" {
  local d="$BATS_TEST_TMPDIR/proj" name notes
  project proj a
  name="$(sb_name "$d")"
  rm -- "$OSHBX_TEST_SBOX/$name"
  touch "$OSHBX_STATE_DIR/$name.mine-a.env" "$OSHBX_STATE_DIR/$name.conflicts"
  saved_state proj
  notes="$(archive_of proj)"
  export MOCK_SANDBOX_LIST='{"sandboxes":[]}'
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output --partial "==> forgotten: $name (its sandbox is gone)"
  assert_output --partial "NOTE: the saved state of $name stays in $OSHBX_STATE_DIR/$name.state: oshbx prune --state removes it"
  assert_not_exists "$OSHBX_STATE_DIR/$name.env"
  assert_not_exists "$OSHBX_STATE_DIR/$name.mine-a.env"
  assert_not_exists "$OSHBX_STATE_DIR/$name.conflicts"
  assert_equal 'a session' "$(saved "$notes" notes)"
}

@test "sandbox-lifecycle: Prune forgets a sandbox that no longer exists (It's still there): a sandbox missing from the list but not gone keeps its state" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  name="$(sb_name "$d")"
  export MOCK_SANDBOX_LIST='{"sandboxes":[]}'
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output '==> nothing to prune'
  assert_file_exists "$OSHBX_STATE_DIR/$name.env"
}

@test "sandbox-lifecycle: Prune forgets a sandbox that no longer exists (A file that isn't a sandbox's): prune leaves what another tool keeps in the state home, and says there is nothing to prune" {
  local f
  mkdir -p -- "$OSHBX_STATE_DIR/notes.state"
  touch "$OSHBX_STATE_DIR/notes.env" "$OSHBX_STATE_DIR/notes.sync.lock" "$OSHBX_STATE_DIR/app-123456.codex-x.env"
  export MOCK_SANDBOX_LIST='{"sandboxes":[]}'
  run oshbx "$BATS_TEST_TMPDIR" prune --state
  assert_success
  assert_output '==> nothing to prune'
  for f in notes.env notes.sync.lock app-123456.codex-x.env; do
    assert_file_exists "$OSHBX_STATE_DIR/$f"
  done
  assert_dir_exists "$OSHBX_STATE_DIR/notes.state"
}

@test "sandbox-lifecycle: Prune (A second page): the sandboxes of both pages are pruned" {
  local d="$BATS_TEST_TMPDIR/proj" o="$BATS_TEST_TMPDIR/other" page1 page2
  made_sandbox "$d"
  made_sandbox "$o"
  page1="{\"sandboxes\":[{\"name\":\"$(sb_name "$d")\",\"annotations\":{\"oshbx-repo\":\"$d\"},\"phase\":\"Stopped\"}],\"next_page_token\":\"more\"}"
  page2="{\"sandboxes\":[{\"name\":\"$(sb_name "$o")\",\"annotations\":{\"oshbx-repo\":\"$o\"},\"phase\":\"Stopped\"}]}"
  export MOCK_SANDBOX_LIST="$page1" MOCK_SANDBOX_LIST_PAGE2="$page2"
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output --partial "==> pruned: $(sb_name "$d") ($d)"
  assert_output --partial "==> pruned: $(sb_name "$o") ($o)"
}

@test "sandbox-lifecycle: Prune (The gateway does not answer): oshbx stops and says so, and nothing is touched" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  name="$(sb_name "$d")"
  export MOCK_SANDBOX_LIST_FAIL=1
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_failure
  assert_output 'ERROR: the OpenShell gateway does not answer'
  assert_file_exists "$OSHBX_STATE_DIR/$name.env"
}

@test "sandbox-lifecycle: Prune (A delete that fails): oshbx warns with the command to run, keeps the state, and exits with 1" {
  local d="$BATS_TEST_TMPDIR/proj" name
  made_sandbox "$d"
  name="$(sb_name "$d")"
  export MOCK_SANDBOX_DELETE_FAIL=1
  listed proj "$d"
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_failure
  assert_equal 1 "$status"
  assert_output --partial "WARNING: $name is not deleted: run 'openshell sandbox delete $name'"
  assert_output --partial 'could not be pruned'
  assert_file_exists "$OSHBX_STATE_DIR/$name.env"
}

@test "sandbox-lifecycle: Listing sandboxes (Sandbox and checkout): oshbx ls prints one line for each, with the top level of its checkout as the second field" {
  export MOCK_SANDBOX_LIST='{"sandboxes":[
  {"name":"a","annotations":{"oshbx-repo":"/a"}},
  {"name":"b","annotations":{"oshbx-repo":"/b/inner"}},
  {"name":"c","annotations":{}}]}'
  run oshbx "$BATS_TEST_TMPDIR" ls
  assert_success
  assert_equal 2 "${#lines[@]}"
  assert_line --index 0 "$(printf 'a\t/a\t')"
  assert_line --index 1 "$(printf 'b\t/b/inner\t')"
  refute_output --partial c
}

@test "sandbox-lifecycle: Listing sandboxes (A second page): oshbx ls prints the sandboxes of both pages" {
  export MOCK_SANDBOX_LIST='{"sandboxes":[{"name":"a","annotations":{"oshbx-repo":"/a"}}],"next_page_token":"more"}'
  export MOCK_SANDBOX_LIST_PAGE2='{"sandboxes":[{"name":"b","annotations":{"oshbx-repo":"/b"}}]}'
  run oshbx "$BATS_TEST_TMPDIR" ls
  assert_success
  assert_equal 2 "${#lines[@]}"
  assert_line --index 0 "$(printf 'a\t/a\t')"
  assert_line --index 1 "$(printf 'b\t/b\t')"
  run grep -c '^openshell sandbox list -o json' "$MOCK_LOG"
  assert_success
  assert_output 2
}

@test "sandbox-lifecycle: Listing sandboxes (A session): the third field of its line is the harness, and stays empty for the other" {
  mkdir -p -- "$OSHBX_STATE_DIR"
  stub_harness claude claude
  exec 8>"$OSHBX_STATE_DIR/a.claude.1.lock"
  flock 8
  exec 9>"$OSHBX_STATE_DIR/a.claude.2.lock"
  flock 9
  export MOCK_SANDBOX_LIST='{"sandboxes":[
  {"name":"a","annotations":{"oshbx-repo":"/a"}},
  {"name":"b","annotations":{"oshbx-repo":"/b"}}]}'
  run oshbx "$BATS_TEST_TMPDIR" ls
  exec 8>&- 9>&-
  assert_success
  assert_line --index 0 "$(printf 'a\t/a\tclaude')"
  assert_line --index 1 "$(printf 'b\t/b\t')"
  plugins_off claude
  run oshbx "$BATS_TEST_TMPDIR" ls
  assert_line --index 0 "$(printf 'a\t/a\t')"
}

@test "sandbox-lifecycle: Listing sandboxes (A gateway that does not answer): oshbx stops and says so, and prints no list" {
  export MOCK_SANDBOX_LIST_FAIL=1
  run oshbx "$BATS_TEST_TMPDIR" ls
  assert_failure
  assert_equal 1 "$status"
  assert_output 'ERROR: the OpenShell gateway does not answer'
}

@test "sandbox-lifecycle: A repository oshbx can work with (Line endings converted on checkin): oshbx stops and says to set core.autocrlf to false or input" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  git -C "$d" config core.autocrlf true
  forget_calls
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "core.autocrlf is on in $d, so oshbx cannot tell an edit from a conversion of line endings"
  assert_output --partial 'Set it to false or input'
  assert_not_called 'openshell sandbox exec'
  git -C "$d" config core.autocrlf input
  run oshbx "$d" pull
  assert_success
  refute_output --partial 'fatal:'
}

@test "sandbox-lifecycle: Stop at the end (No such sandbox): a command that ends makes no call to stop a sandbox that is not there" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  forget_calls
  run oshbx "$d" discard
  assert_success
  assert_output --partial 'is gone: there was nothing left to keep'
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$OSHBX_STATE_DIR/$(sb_name "$d").env" '^base_tree=$'
  assert_equal 1 "$(grep -c '^openshell sandbox stop' "$MOCK_LOG")"
}

@test "sandbox-lifecycle: Discard keeps a copy first (An orphan branch): the tree the sandbox holds on a branch without a commit is kept under a ref" {
  local d="$BATS_TEST_TMPDIR/proj" name ref
  project proj a
  name="$(sb_name "$d")"
  git -C "$(sb "$d")" checkout -q --orphan fresh
  echo agent >>"$(sb "$d")/a"
  run oshbx "$d" discard
  assert_success
  assert_output --partial "its tree is kept in refs/oshbx-sync/$name.discarded-"
  ref="$(git -C "$d" for-each-ref --format='%(refname)' "refs/oshbx-sync/$name.discarded-*")"
  assert_file_contains "$d/a" a
  assert_equal "$(printf 'a\nagent')" "$(git -C "$d" show "$ref:a")"
}

@test "sandbox-lifecycle: Stop at the end (No such sandbox): a replacement whose creation fails makes no call to stop the sandbox it deleted" {
  local d="$BATS_TEST_TMPDIR/proj" n
  ready proj a
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  n="$(sb_name "$d")"
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout" "$OSHBX_TEST_SBOX/provider-two"
  forget_calls
  run oshbx "$d"
  assert_failure
  assert_output --partial 'ERROR: provider two not found'
  assert_not_exists "$OSHBX_TEST_SBOX/$n"
  assert_file_contains "$MOCK_LOG" "^openshell sandbox delete $n"
  assert_not_called 'openshell sandbox stop'
}

@test "sandbox-lifecycle: Stop with open conflicts (Open conflicts): nothing is pulled, oshbx says why, and the sandbox is stopped" {
  local d="$BATS_TEST_TMPDIR/proj" n
  ready proj a
  run oshbx "$d" push
  assert_success
  n="$(sb_name "$d")"
  echo host >>"$d/a"
  echo agent >>"$(sb "$d")/a"
  run oshbx "$d" pull
  assert_success
  assert_output --partial '1 to resolve; git status shows them'
  rm -f -- "$OSHBX_TEST_SBOX/$n.stopped"
  forget_calls
  run oshbx "$d" stop
  assert_success
  assert_output --partial "not pulled: 1 to resolve from the last pull of $n (git status shows them)"
  assert_file_exists "$OSHBX_TEST_SBOX/$n.stopped"
  assert_not_called 'openshell sandbox download'
  assert_file_exists "$OSHBX_STATE_DIR/$n.conflicts"
}
