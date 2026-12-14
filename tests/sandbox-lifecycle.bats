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

@test "sandbox-lifecycle: A repository oshbx can work with — A shallow clone — oshbx stops and says to run git fetch --unshallow first" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  git clone -q --depth 1 "file://$d" "$BATS_TEST_TMPDIR/shallow"
  run oshbx "$BATS_TEST_TMPDIR/shallow" push
  assert_failure
  assert_output --partial 'shallow clone'
  assert_output --partial 'git fetch --unshallow'
}

@test "sandbox-lifecycle: A repository oshbx can work with — Not a repository — oshbx stops and says that it needs git to carry commits back" {
  mkdir -p -- "$BATS_TEST_TMPDIR/plain"
  run oshbx "$BATS_TEST_TMPDIR/plain" push
  assert_failure
  assert_output --partial "not a git repository: $BATS_TEST_TMPDIR/plain (oshbx needs git to carry commits back)"
}

@test "sandbox-lifecycle: A repository oshbx can work with — The home directory — oshbx refuses to sandbox it" {
  git init -q -b main "$HOME"
  git -C "$HOME" commit -q --allow-empty -m init
  run bash -c 'cd -- "$1" && bash "$2" push' _ "$HOME" "$OSHBX"
  assert_failure
  assert_output --partial "refusing to sandbox '$HOME'"
}

@test "sandbox-lifecycle: A repository with no commit — No commit — oshbx stops and says to run git commit --allow-empty -m init first" {
  local d="$BATS_TEST_TMPDIR/proj"
  git init -q -b main "$d"
  run oshbx "$d" push
  assert_failure
  assert_output --partial 'no commits'
  assert_output --partial 'git commit --allow-empty -m init'
  assert_file_not_exists "$OSHBX_TEST_SBOX/$(sb_name "$d")"
}

@test "sandbox-lifecycle: Name of a sandbox — A long directory name — the sandbox is named with 18 characters, and the checkout keeps the whole name" {
  local d name
  ready a-very-long-basename
  d="$BATS_TEST_TMPDIR/a-very-long-basename"
  run oshbx "$d" rebuild
  assert_success
  name="$(sed -n 's/^openshell sandbox create .* --name \([^ ]*\) .*/\1/p' "$MOCK_LOG")"
  assert_equal 18 "${#name}"
  assert_output --partial -- '-> /sandbox/a-very-long-basename'
}

@test "sandbox-lifecycle: One sandbox per repository — Two agents on — one sandbox receives the push, and its image holds both agents" {
  local d="$BATS_TEST_TMPDIR/proj" a b
  ready proj
  stub_agent b
  a="$OSHBX_CFG/agents/a/image"
  b="$OSHBX_CFG/agents/b/image"
  mkdir -p -- "$a" "$b" "$OSHBX_CFG"
  printf 'agent=a\n' >"$OSHBX_CFG/config"
  printf 'ARG BASE\nFROM ${BASE}\n' >"$a/Dockerfile"
  printf 'ARG BASE\nFROM ${BASE}\n' >"$b/Dockerfile"
  : >"$a/a-marker"
  : >"$b/b-marker"
  run oshbx "$d" rebuild
  assert_success
  run grep -c '^openshell sandbox create' "$MOCK_LOG"
  assert_output 1
  run grep -c '^openshell sandbox create .* --name '"$(sb_name "$d")"' ' "$MOCK_LOG"
  assert_output 1
  run grep -E 'docker build context: [ab]-marker' "$MOCK_LOG"
  assert_success
  assert_line --index 0 'docker build context: a-marker'
  assert_line --index 1 'docker build context: b-marker'
  forget_calls
  run oshbx "$d" push
  assert_success
  assert_output --partial "push $d -> $(sb_name "$d"):/sandbox/proj"
  run bash -c 'find "$1" -name "osb-*.env" | wc -l' _ "$OSHBX_STATE_DIR"
  assert_output 1
}

@test "sandbox-lifecycle: The checkout in the sandbox — Where the tree lands — a repository whose directory is named app has its tree at /sandbox/app" {
  local d="$BATS_TEST_TMPDIR/app"
  project app a
  run oshbx "$d" push
  assert_success
  assert_file_exists "$OSHBX_TEST_ROOT/app/a"
  assert_output --partial "-> $(sb_name "$d"):/sandbox/app"
  assert_equal /sandbox/app "$(state_of "$d" target)"
}

@test "sandbox-lifecycle: The state file — Written at creation — a sandbox oshbx creates has its state file from the start, empty until the first push" {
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

@test "sandbox-lifecycle: Creation — A profile without a provider — oshbx stops before creating the sandbox and says to run oshbx setup" {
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

@test "sandbox-lifecycle: Creation — The annotation — oshbx ls names the repository of a sandbox from its annotation" {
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

@test "sandbox-lifecycle: A failed creation leaves nothing to stop — Creation fails — oshbx stops with the error and makes no call to stop the sandbox" {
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

@test "sandbox-lifecycle: A failed creation leaves nothing to stop — A signal during the creation — the sandbox is deleted, and none of it is left" {
  local d="$BATS_TEST_TMPDIR/proj" n log="$BATS_TEST_TMPDIR/session.log" i sig pid rc
  ready proj
  agent_binary a 'true'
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

@test "sandbox-lifecycle: Start — In Error — oshbx stops the sandbox before it starts it" {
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

@test "sandbox-lifecycle: Start — It does not start — oshbx prints that the sandbox does not start, with what OpenShell said" {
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

@test "sandbox-lifecycle: The layout marker — A stale marker — the sandbox is pulled and replaced" {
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

@test "sandbox-lifecycle: The layout marker — A matching marker — the sandbox is kept" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  agent_binary a 'true'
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

@test "sandbox-lifecycle: The layout marker — A marker that cannot be read — oshbx stops, and nothing is pulled or replaced" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  agent_binary a 'true'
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

@test "sandbox-lifecycle: The checkout stays where it is — A move is refused — the checkout is the mount point of a volume of its own, which the sandbox user cannot move" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  agent_binary a 'true'
  run oshbx "$d"
  assert_success
  assert_equal "$(checkout_mount "$d")" "$(mounts)"
}

@test "sandbox-lifecycle: The checkout stays where it is — A synced directory that appears — a session pulls the sandbox and replaces it with a mount for that directory, and a rebuild mounts it too" {
  local d="$BATS_TEST_TMPDIR/proj" n
  ready proj a b
  agent_binary a 'true'
  store_plugin
  run oshbx "$d"
  n="$(sb_name "$d")"
  echo agent >>"$(sb "$d")/b"
  touch "$DECLARE"
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial "no mount for /sandbox/store, a directory oshbx syncs: replacing $n"
  pulled_before_replaced
  assert_file_contains "$d/b" agent
  assert_equal "$(checkout_mount "$d")
$(mount_entry "$n-checkout.p.s" /sandbox/store)" "$(mounts)"
  assert_file_contains "$MOCK_LOG" "^openshell sandbox create .* --annotation oshbx-sync=/sandbox/proj,/sandbox/store$"
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial 'sandbox exists'
  assert_not_called 'openshell sandbox delete'
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_equal "$(checkout_mount "$d")
$(mount_entry "$n-checkout.p.s" /sandbox/store)" "$(mounts)"
}

@test "sandbox-lifecycle: The checkout stays where it is — A session that joins — it is refused, as a session that joins never replaces" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  stub_agent b
  agent_binary a 'true'
  store_plugin
  run oshbx "$d" a
  assert_success
  touch "$DECLARE"
  forget_calls
  exec 9>"$OSHBX_STATE_DIR/$(sb_name "$d").a.1.lock"
  flock 9
  run oshbx "$d" b
  exec 9>&-
  assert_failure
  assert_output --partial 'the sandbox would be replaced: no mount for /sandbox/store'
  assert_output --partial 'a session of a runs'
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-lifecycle: The checkout stays where it is — A synced directory that is no longer declared — nothing is replaced, nor when the hook fails" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  agent_binary a 'true'
  store_plugin
  touch "$DECLARE"
  run oshbx "$d"
  rm "$DECLARE"
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial 'sandbox exists'
  refute_output --partial 'replacing'
  assert_not_called 'openshell sandbox delete'
  write_plugin p <<'PLUGIN'
p_checkouts() { return 1; }
PLUGIN
  run oshbx "$d"
  assert_success
  assert_output --partial 'the checkouts hook of plugin p failed'
  refute_output --partial 'replacing'
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-lifecycle: The checkout stays where it is — A pull or a stop — neither runs the hooks, so neither replaces the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  agent_binary a 'true'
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

@test "sandbox-lifecycle: Not replaced with unsynced work — Unsynced work — nothing is deleted, and oshbx names the two ways out" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  printf 'a\n' >"$d/a"
  git -C "$d" add a
  git -C "$d" commit -qm a
  oshbx "$d" push
  echo agent >>"$(sb "$d")/a"
  export MOCK_SANDBOX_START_FAIL=boom
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'holds unsynced work or cannot be read; nothing was deleted'
  assert_output --partial "Pull it with 'oshbx pull $d'"
  assert_output --partial "oshbx discard $d"
  assert_not_called 'openshell sandbox delete'
  export MOCK_SANDBOX_GET_FAIL='cannot read'
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'cannot read sandbox'
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-lifecycle: Not replaced with unsynced work — Nothing to lose — a sandbox that does not start and holds no unsynced work is replaced" {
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

@test "sandbox-lifecycle: Not replaced with unsynced work — An extra checkout that cannot be read — nothing is deleted, and oshbx names that checkout and the two ways out" {
  local d="$BATS_TEST_TMPDIR/proj" n st
  ready proj a
  store_plugin
  : >"$DECLARE"
  agent_binary a 'true'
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
  assert_output --partial "the checkout of ${n}.p-s.env in ${n} holds unsynced work or cannot be read; nothing was deleted"
  assert_output --partial "Run 'oshbx pull $d'"
  assert_output --partial "run 'oshbx discard $d' to drop the work"
  assert_not_called 'openshell sandbox delete'
  assert_file_exists "$st"
}

@test "sandbox-lifecycle: A pull before a replacement — The pull fails — the sandbox is not replaced" {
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

@test "sandbox-lifecycle: An unknown sandbox is left alone — A push — nothing is pushed into a sandbox without a state file, and its checkout stays as it is" {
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

@test "sandbox-lifecycle: An unknown sandbox is left alone — A pull — oshbx refuses it and names oshbx discard" {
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

@test "sandbox-lifecycle: An unknown sandbox is left alone — A push while it cannot be read — oshbx names that, and does not call the sandbox unknown" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  rm "$OSHBX_STATE_DIR/$(sb_name "$d").env"
  export MOCK_SANDBOX_GET_FAIL=boom
  run oshbx "$d" push
  assert_failure
  assert_output --partial 'cannot read sandbox'
  refute_output --partial 'has no state file'
}

@test "sandbox-lifecycle: An unknown sandbox is left alone — No sandbox at all — a pull without a state file and no sandbox says there is nothing to pull" {
  local d="$BATS_TEST_TMPDIR/proj"
  git init -q -b main "$d"
  git -C "$d" commit -q --allow-empty -m init
  run oshbx "$d" pull
  assert_success
  assert_output --partial "nothing to pull (no state file for $(sb_name "$d"))"
}

@test "sandbox-lifecycle: Stopping an unknown sandbox loses nothing — Stop without a state file — the sandbox is stopped and no pull is made" {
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

@test "sandbox-lifecycle: Stop at the end — A failed pull — the sandbox is stopped at the end of a pull that failed" {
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

@test "sandbox-lifecycle: Stop at the end — It cannot be stopped — oshbx prints a warning with openshell sandbox stop <name>" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  name="$(sb_name "$d")"
  export MOCK_SANDBOX_STOP_FAIL=1
  run oshbx "$d" pull
  assert_success
  assert_output --partial "WARNING: $name is not stopped: run 'openshell sandbox stop $name'"
}

@test "sandbox-lifecycle: Discard keeps a copy first — What is kept — a ref holds the tree, and the state files, the conflict records and the extra checkouts are gone" {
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

@test "sandbox-lifecycle: Discard keeps a copy first — Nothing was pushed — nothing is kept, and oshbx says the next session starts it from the working tree" {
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

@test "sandbox-lifecycle: Discard of a sandbox that is gone — Gone — oshbx says there was nothing left to keep, and removes its state file" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  use_bundled plugin docker
  name="$(sb_name "$d")"
  rm "$OSHBX_TEST_SBOX/$name"
  mkdir -p -- "$OSHBX_TEST_SBOX/volumes"
  touch "$OSHBX_TEST_SBOX/volumes/$name-checkout" "$OSHBX_TEST_SBOX/volumes/$name-checkout.mine-one" \
    "$OSHBX_TEST_SBOX/volumes/$name-data"
  forget_calls
  run oshbx "$d" discard
  assert_success
  assert_output --partial 'is gone: there was nothing left to keep'
  assert_not_exists "$OSHBX_STATE_DIR/$name.env"
  assert_file_exists "$OSHBX_TEST_SBOX/volumes/$name-data"
  assert_output --partial "the volumes of its agents stay; remove them with 'docker volume rm' when you want that: $name-data"
  run grep '^docker volume rm' "$MOCK_LOG"
  assert_output "$(printf 'docker volume rm %s-checkout\ndocker volume rm %s-checkout.mine-one' "$name" "$name")"
  assert_not_exists "$OSHBX_TEST_SBOX/volumes/$name-checkout"
  assert_not_exists "$OSHBX_TEST_SBOX/volumes/$name-checkout.mine-one"
}

@test "sandbox-lifecycle: Discard keeps the whole tree of an unknown sandbox — Then oshbx makes it anew — the tree was kept under a ref, and oshbx creates the sandbox from the working tree" {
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

@test "sandbox-lifecycle: Discard keeps the whole tree of an unknown sandbox — In the SHA-256 object format — the tree is kept under a ref, compared with the empty tree of that form" {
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

@test "sandbox-lifecycle: Discard keeps what can be read — A base tree that is no tree id — the tree the sandbox holds is kept under a ref" {
  local d="$BATS_TEST_TMPDIR/proj" name ref
  project proj a
  name="$(sb_name "$d")"
  sed -i 's/^base_tree=.*/base_tree=not-a-tree-id/' "$OSHBX_STATE_DIR/$name.env"
  echo agent >>"$(sb "$d")/a"
  run oshbx "$d" discard
  assert_success
  assert_output --partial "its tree is kept in refs/oshbx-sync/$name.discarded-"
  ref="$(git -C "$d" for-each-ref --format='%(refname)' "refs/oshbx-sync/$name.discarded-*")"
  assert_equal "$(printf 'a\nagent')" "$(git -C "$d" show "$ref:a")"
}

@test "sandbox-lifecycle: Discard keeps what can be read — The tree of the last sync is gone from the sandbox — oshbx discard keeps its whole tree under a ref" {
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

@test "sandbox-lifecycle: Discard keeps what can be read — An extra checkout whose host checkout is gone — that checkout is named as not kept, and the sandbox's own state file is dealt with as usual" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  name="$(sb_name "$d")"
  gone_checkout_state "$d"
  run oshbx "$d" discard
  assert_success
  assert_output --partial 'mine-a.env: its tree cannot be read'
  assert_not_exists "$OSHBX_STATE_DIR/$name.mine-a.env"
  assert_equal '' "$(state_of "$d" base_tree)"
}

@test "sandbox-lifecycle: A discard that cannot start the sandbox — It does not start — oshbx warns that its work is dropped, and the sandbox is forgotten" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  name="$(sb_name "$d")"
  echo agent >>"$(sb "$d")/a"
  export MOCK_SANDBOX_START_FAIL=1
  run oshbx "$d" discard
  assert_success
  assert_output --partial "WARNING: $name does not start: its work cannot be kept, and is dropped"
  assert_output --partial "discarded: the next oshbx starts $name from your working tree"
  assert_equal '' "$(state_of "$d" base_tree)"
  run git -C "$d" for-each-ref --format='%(refname)' "refs/oshbx-sync/$name.discarded-*"
  assert_success
  assert_output ''
}

@test "sandbox-lifecycle: Halt — Unused sandboxes — three oshbx sandboxes up, none with a session: all three are stopped" {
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

@test "sandbox-lifecycle: Halt — One with a session — that one is left running and the others are stopped" {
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

@test "sandbox-lifecycle: Halt — A sandbox being synced — one with its sync lock held by a running command is left alone" {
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

@test "sandbox-lifecycle: Halt — The gateway does not answer — after 30 tries oshbx stops and says that the OpenShell gateway does not answer" {
  mkdir -p -- "$OSHBX_STATE_DIR"
  export MOCK_SANDBOX_LIST_FAIL=1
  agent_binary sleep 'exit 0'
  run oshbx "$BATS_TEST_TMPDIR" halt
  assert_failure
  assert_output --partial 'the OpenShell gateway does not answer'
  assert_equal 31 "$(grep -c '^openshell sandbox list' "$MOCK_LOG")"
}

@test "sandbox-lifecycle: Prune — Nothing to lose — a stopped sandbox whose checkouts are as the last sync left them is deleted with its state" {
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

@test "sandbox-lifecycle: Prune — Unsynced work — a sandbox whose checkout differs from its last sync is skipped, and the message names the two ways out" {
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

@test "sandbox-lifecycle: Prune — Unsynced work — work in an extra checkout keeps the sandbox" {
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

@test "sandbox-lifecycle: Prune — Unsynced work — an extra checkout whose state file names no sandbox directory keeps the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" name
  ready proj a
  declared_store
  oshbx "$d" push
  name="$(sb_name "$d")"
  sed -i '/^target=/d' "$OSHBX_STATE_DIR/$name.mine-one.env"
  listed proj "$d"
  forget_calls
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output --partial "skipped: $name: it holds unsynced work or cannot be read"
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-lifecycle: Prune — Nothing was pushed — a sandbox nothing was pushed into is deleted without being started" {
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

@test "sandbox-lifecycle: Prune — Not stopped — a sandbox in another phase is skipped, and the message names the phase" {
  local name
  name="$(sb_name "$BATS_TEST_TMPDIR/proj")"
  listed proj "$BATS_TEST_TMPDIR/proj" Ready
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output "skipped: $name: it is Ready, not Stopped (oshbx halt stops it)
==> nothing to prune"
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-lifecycle: Prune — A session — a sandbox a session uses is skipped, and the message names the agents" {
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

@test "sandbox-lifecycle: Prune — Being synced — a sandbox whose sync lock is held is left alone" {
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

@test "sandbox-lifecycle: Prune — An unknown sandbox — a sandbox without a state file is skipped, and the message names the two ways out" {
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

@test "sandbox-lifecycle: Prune — It does not start — a sandbox that does not start is skipped, and the message says to delete it by hand" {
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

@test "sandbox-lifecycle: Prune forgets a sandbox that is gone — A sandbox that is gone — the state of a sandbox OpenShell no longer lists is removed, and oshbx says so" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  name="$(sb_name "$d")"
  rm -- "$OSHBX_TEST_SBOX/$name"
  touch "$OSHBX_STATE_DIR/$name.mine-a.env" "$OSHBX_STATE_DIR/$name.conflicts"
  export MOCK_SANDBOX_LIST='{"sandboxes":[]}'
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output "==> forgotten: $name (its sandbox is gone)"
  assert_not_exists "$OSHBX_STATE_DIR/$name.env"
  assert_not_exists "$OSHBX_STATE_DIR/$name.mine-a.env"
  assert_not_exists "$OSHBX_STATE_DIR/$name.conflicts"
}

@test "sandbox-lifecycle: Prune forgets a sandbox that is gone — It is still there — a sandbox missing from the list but not gone keeps its state" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  name="$(sb_name "$d")"
  export MOCK_SANDBOX_LIST='{"sandboxes":[]}'
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output '==> nothing to prune'
  assert_file_exists "$OSHBX_STATE_DIR/$name.env"
}

@test "sandbox-lifecycle: Prune — A second page — the sandboxes of both pages are pruned" {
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

@test "sandbox-lifecycle: Prune — The gateway does not answer — oshbx stops and says so, and nothing is touched" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  name="$(sb_name "$d")"
  export MOCK_SANDBOX_LIST_FAIL=1
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_failure
  assert_output 'ERROR: the OpenShell gateway does not answer'
  assert_file_exists "$OSHBX_STATE_DIR/$name.env"
}

@test "sandbox-lifecycle: Prune — A delete that fails — oshbx warns with the command to run, keeps the state, and exits with 1" {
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

@test "sandbox-lifecycle: Listing sandboxes — Sandbox and checkout — oshbx ls prints one line for each, with the top level of its checkout as the second field" {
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

@test "sandbox-lifecycle: Listing sandboxes — A second page — oshbx ls prints the sandboxes of both pages" {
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

@test "sandbox-lifecycle: Listing sandboxes — A session — the third field of its line is the agent, and stays empty for the other" {
  mkdir -p -- "$OSHBX_STATE_DIR" "$OSHBX_CFG/agents/claude"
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
  rm -rf -- "$OSHBX_CFG/agents/claude"
  run oshbx "$BATS_TEST_TMPDIR" ls
  assert_line --index 0 "$(printf 'a\t/a\t')"
}

@test "sandbox-lifecycle: Listing sandboxes — A gateway that does not answer — oshbx stops and says so, and prints no list" {
  export MOCK_SANDBOX_LIST_FAIL=1
  run oshbx "$BATS_TEST_TMPDIR" ls
  assert_failure
  assert_equal 1 "$status"
  assert_output 'ERROR: the OpenShell gateway does not answer'
}

@test "sandbox-lifecycle: A repository oshbx can work with — Line endings converted on checkin — oshbx stops and says to set core.autocrlf to false or input" {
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

@test "sandbox-lifecycle: Stop at the end — No such sandbox — a command that ends makes no call to stop a sandbox that is not there" {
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

@test "sandbox-lifecycle: Discard keeps a copy first — An orphan branch — the tree the sandbox holds on a branch without a commit is kept under a ref" {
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

@test "sandbox-lifecycle: Stop at the end — No such sandbox — a replacement whose creation fails makes no call to stop the sandbox it deleted" {
  local d="$BATS_TEST_TMPDIR/proj" n
  ready proj a
  agent_binary a 'true'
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

@test "sandbox-lifecycle: Stop with open conflicts — Open conflicts — nothing is pulled, oshbx says why, and the sandbox is stopped" {
  local d="$BATS_TEST_TMPDIR/proj" n
  ready proj a
  run oshbx "$d" push
  assert_success
  n="$(sb_name "$d")"
  echo host >>"$d/a"
  echo agent >>"$(sb "$d")/a"
  run oshbx "$d" pull
  assert_success
  assert_output --partial '1 conflict(s); git status shows them'
  rm -f -- "$OSHBX_TEST_SBOX/$n.stopped"
  forget_calls
  run oshbx "$d" stop
  assert_success
  assert_output --partial "not pulled: 1 conflict(s) of the last pull of $n are unresolved (git status shows them)"
  assert_file_exists "$OSHBX_TEST_SBOX/$n.stopped"
  assert_not_called 'openshell sandbox download'
  assert_file_exists "$OSHBX_STATE_DIR/$n.conflicts"
}
