#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

no_sandbox() {
  ready "$1"
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$BATS_TEST_TMPDIR/$1")"
}
# The directory the plugin mine persists, where the mock keeps the files of the sandbox.
mine() { echo "$OSHBX_TEST_ROOT/.local/share/mine"; }
# The copy of that directory on the machine, for the project $1.
copy_of() { echo "$OSHBX_STATE_DIR/$(sb_name "$BATS_TEST_TMPDIR/$1").state/sandbox/.local/share/mine"; }
# The plugin mine persists one directory of the sandbox.
persist_mine() {
  write_plugin mine <<'PLUGIN'
oshbx_persist /sandbox/.local/share/mine
PLUGIN
}
# A session of proj that writes a note into the directory mine persists.
persisted_session() {
  ready proj a
  persist_mine
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'mkdir -p "$OSHBX_TEST_ROOT/.local/share/mine"; echo "a session" >"$OSHBX_TEST_ROOT/.local/share/mine/notes"'
  oshbx "$BATS_TEST_TMPDIR/proj" push
  run oshbx "$BATS_TEST_TMPDIR/proj"
}

@test "sandbox-volumes: A persisted directory is saved on the machine (The sessions and the history): both directories of a harness are saved under <sandbox>.state, each at its path of the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" name
  ready proj a
  cat >>"$OSHBX_CFG/plugins/a/plugin.sh" <<'PLUGIN'
oshbx_persist /sandbox/.local/share/opencode
oshbx_persist /sandbox/.local/state/opencode
PLUGIN
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'mkdir -p "$OSHBX_TEST_ROOT/.local/share/opencode" "$OSHBX_TEST_ROOT/.local/state/opencode"
    echo "a session" >"$OSHBX_TEST_ROOT/.local/share/opencode/session"
    echo "the history" >"$OSHBX_TEST_ROOT/.local/state/opencode/history"'
  oshbx "$d" push
  run oshbx "$d"
  assert_success
  name="$(sb_name "$d")"
  assert_file_contains "$OSHBX_STATE_DIR/$name.state/sandbox/.local/share/opencode/session" 'a session'
  assert_file_contains "$OSHBX_STATE_DIR/$name.state/sandbox/.local/state/opencode/history" 'the history'
}

@test "sandbox-volumes: A persisted directory is saved on the machine (A replacement sandbox): what a plugin persisted is back in the new sandbox, from its copy" {
  local d="$BATS_TEST_TMPDIR/proj" n notes copy
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  notes="$(mine)/notes"
  copy="$(copy_of proj)"
  assert_file_contains "$copy/notes" 'a session'
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial "replacing $n"
  assert_file_contains "$notes" 'a session'
}

@test "sandbox-volumes: A persisted directory is saved on the machine (A plugin that persists): the directory is a plain directory of the sandbox, and the session goes on" {
  local d="$BATS_TEST_TMPDIR/proj" n notes="$OSHBX_TEST_ROOT/.local/share/mine/notes"
  no_sandbox proj
  persist_mine
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'mkdir -p "$OSHBX_TEST_ROOT/.local/share/mine"; echo "a session" >"$OSHBX_TEST_ROOT/.local/share/mine/notes"'
  n="$(sb_name "$d")"
  run oshbx "$d"
  assert_success
  assert_file_contains "$notes" 'a session'
  assert_equal '' "$(mounts)"
  assert_not_called '^docker volume'
  assert_not_called 'openshell sandbox create .*--driver-config-json'
  assert_not_exists "$OSHBX_TEST_SBOX/volumes/$n-data"
}

@test "sandbox-volumes: A persisted directory is saved on the machine (Without a driver plugin): with from= and no driver plugin, the directory is saved and a replacement sandbox gets it back" {
  local d="$BATS_TEST_TMPDIR/proj" n notes="$OSHBX_TEST_ROOT/.local/share/mine/notes" copy
  ready proj a
  plugins_off docker
  printf 'from=ghcr.io/example/sandbox:latest\n' >>"$OSHBX_CFG/config"
  persist_mine
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'mkdir -p "$OSHBX_TEST_ROOT/.local/share/mine"; echo "a session" >"$OSHBX_TEST_ROOT/.local/share/mine/notes"'
  oshbx "$d" push
  run oshbx "$d"
  assert_success
  n="$(sb_name "$d")"
  copy="$(copy_of proj)"
  assert_file_contains "$copy/notes" 'a session'
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial "replacing $n"
  assert_file_contains "$notes" 'a session'
  assert_not_called '^docker '
}

@test "sandbox-volumes: A pull saves the state (The end of the last session): the pull of the tree comes first, and the save follows" {
  local d="$BATS_TEST_TMPDIR/proj"
  persisted_session
  assert_success
  assert_file_contains "$(copy_of proj)/notes" 'a session'
  assert_file_matches "$MOCK_LOG" '^openshell sandbox download \S+ /sandbox/\.local/share/mine '
  run awk '/\.oshbx-sync-out /{p = 1} /\/sandbox\/\.local\/share\/mine /{exit !p}' "$MOCK_LOG"
  assert_success
}

@test "sandbox-volumes: A pull saves the state (Another session still runs): oshbx doesn't save while another session uses the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" n
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  rm -rf -- "$OSHBX_STATE_DIR/$n.state"
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'mkdir -p "$OSHBX_TEST_ROOT/.local/share/mine"; echo "later" >"$OSHBX_TEST_ROOT/.local/share/mine/notes"'
  exec 9>"$OSHBX_STATE_DIR/$n.claude.1.lock"
  flock 9
  run oshbx "$d"
  assert_success
  assert_output --partial "joining the session of claude on $n"
  assert_not_exists "$OSHBX_STATE_DIR/$n.state"
  run oshbx "$d" pull
  assert_success
  assert_not_exists "$OSHBX_STATE_DIR/$n.state"
  exec 9>&-
}

@test "sandbox-volumes: A pull saves the state (The pull before a push): the pull that runs before a push doesn't save" {
  local d="$BATS_TEST_TMPDIR/proj" n
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  rm -rf -- "$OSHBX_STATE_DIR/$n.state"
  echo later >"$(mine)/notes"
  run oshbx "$d" push
  assert_success
  assert_not_exists "$OSHBX_STATE_DIR/$n.state"
}

@test "sandbox-volumes: A pull saves the state (The pull before a replacement): the state is saved before oshbx deletes the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" n
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  rm -rf -- "$OSHBX_STATE_DIR/$n.state"
  echo later >"$(mine)/notes"
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial "replacing $n"
  assert_file_contains "$(copy_of proj)/notes" later
  assert_file_contains "$(mine)/notes" later
  awk '/^openshell sandbox download/{p = 1} /^openshell sandbox delete/{exit !p}' "$MOCK_LOG"
}

@test "sandbox-volumes: A pull saves the state (A pull by hand): oshbx pull saves each persisted directory" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  persist_mine
  oshbx "$d" push
  mkdir -p -- "$(mine)"
  echo "a session" >"$(mine)/notes"
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$(copy_of proj)/notes" 'a session'
}

@test "sandbox-volumes: A pull saves the state (The pull of the tree fails): the state is saved all the same, and the failure is reported" {
  local d="$BATS_TEST_TMPDIR/proj" n
  ready proj a
  persist_mine
  oshbx "$d" push
  n="$(sb_name "$d")"
  mkdir -p -- "$(mine)"
  echo "a session" >"$(mine)/notes"
  export MOCK_EXEC_FAIL=snap
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "ERROR: cannot read the changes in $n:/sandbox/proj (step: snap)"
  assert_file_contains "$(copy_of proj)/notes" 'a session'
}

@test "sandbox-volumes: Saved state is data (A link in the state): the copy has no link, and oshbx says it dropped two" {
  local d="$BATS_TEST_TMPDIR/proj" n m copy
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  m="$(mine)"
  copy="$(copy_of proj)"
  mkdir -p -- "$m/inner"
  echo a file >"$m/file"
  ln -s /etc/passwd "$m/link"
  ln -s file "$m/inner/link2"
  run oshbx "$d" pull
  assert_success
  assert_output --partial "WARNING: $n:/sandbox/.local/share/mine: 2 links are not saved"
  assert_file_contains "$copy/file" 'a file'
  assert_not_exists "$copy/link"
  assert_not_exists "$copy/inner/link2"
  assert_dir_exists "$copy/inner"
}

@test "sandbox-volumes: Saved state is data (A socket): a socket and a FIFO are dropped, and oshbx doesn't mention them" {
  local d="$BATS_TEST_TMPDIR/proj" m copy
  persisted_session
  assert_success
  m="$(mine)"
  copy="$(copy_of proj)"
  socket_file "$m/sock"
  mkfifo "$m/fifo"
  run oshbx "$d" pull
  assert_success
  refute_output --partial 'WARNING'
  assert_not_exists "$copy/sock"
  assert_not_exists "$copy/fifo"
  assert_file_contains "$copy/notes" 'a session'
}

@test "sandbox-volumes: Saved state is data (Modes): every file of the copy is 0600 and every directory 0700" {
  local d="$BATS_TEST_TMPDIR/proj" n m copy
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  m="$(mine)"
  copy="$(copy_of proj)"
  echo a file >"$m/file"
  chmod 644 "$m/file"
  mkdir -- "$m/dir"
  chmod 755 "$m/dir"
  echo '#!/bin/sh' >"$m/dir/run"
  chmod 755 "$m/dir/run"
  run oshbx "$d" pull
  assert_success
  assert_equal 700 "$(file_mode "$OSHBX_STATE_DIR/$n.state")"
  assert_equal 600 "$(file_mode "$copy/file")"
  assert_equal 700 "$(file_mode "$copy/dir")"
  assert_equal 600 "$(file_mode "$copy/dir/run")"
}

@test "sandbox-volumes: Saved state is data (An interrupted save): a copy half written is never the copy, and the last whole one is still there" {
  local d="$BATS_TEST_TMPDIR/proj" copy
  persisted_session
  assert_success
  copy="$(copy_of proj)"
  mkdir -p -- "$copy.new"
  echo half >"$copy.new/notes"
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$copy/notes" 'a session'
  assert_not_exists "$copy.new"
  assert_not_exists "$copy.old"
}

@test "sandbox-volumes: A pull never replaces a copy with nothing (The agent emptied it): the copy stays as it was, and oshbx names oshbx rebuild" {
  local d="$BATS_TEST_TMPDIR/proj" n copy
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  copy="$(copy_of proj)"
  rm -rf -- "$(mine)"
  forget_calls
  run oshbx "$d" pull
  assert_success
  assert_output --partial "WARNING: $n:/sandbox/.local/share/mine is gone, so its saved copy stays as it is: run 'oshbx rebuild $d' to put the copy into the sandbox again"
  assert_not_called 'openshell sandbox download \S+ /sandbox/\.local'
  assert_file_contains "$copy/notes" 'a session'
  mkdir -- "$(mine)"
  run oshbx "$d" pull
  assert_success
  assert_output --partial "WARNING: $n:/sandbox/.local/share/mine is empty, so its saved copy stays as it is: run 'oshbx rebuild $d'"
  assert_file_contains "$copy/notes" 'a session'
}

@test "sandbox-volumes: A pull never replaces a copy with nothing (A link in its place): the copy stays, and oshbx names oshbx rebuild" {
  local d="$BATS_TEST_TMPDIR/proj" n copy
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  copy="$(copy_of proj)"
  rm -rf -- "$(mine)"
  ln -s /etc "$(mine)"
  run oshbx "$d" pull
  assert_success
  assert_output --partial "WARNING: $n:/sandbox/.local/share/mine is a link, so its saved copy stays as it is: run 'oshbx rebuild $d'"
  assert_file_contains "$copy/notes" 'a session'
  assert_not_exists "$copy/etc"
}

@test "sandbox-volumes: A pull never replaces a copy with nothing (A directory never saved): oshbx goes on, with no warning and no copy" {
  local d="$BATS_TEST_TMPDIR/proj" n
  ready proj a
  persist_mine
  oshbx "$d" push
  n="$(sb_name "$d")"
  run oshbx "$d" pull
  assert_success
  refute_output --partial 'WARNING'
  assert_not_exists "$OSHBX_STATE_DIR/$n.state"
  mkdir -p -- "$(mine)"
  run oshbx "$d" pull
  assert_success
  refute_output --partial 'WARNING'
  assert_not_exists "$OSHBX_STATE_DIR/$n.state"
}

@test "sandbox-volumes: A failed restore removes the sandbox (The upload fails): oshbx deletes the sandbox and says what OpenShell said, and the copy is still there" {
  local d="$BATS_TEST_TMPDIR/proj" n copy
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  copy="$(copy_of proj)"
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  forget_calls
  export MOCK_UPLOAD_FAIL='/sandbox/\.local/share$'
  run oshbx "$d" rebuild
  assert_equal 1 "$status"
  assert_output --partial 'Error: mock openshell: cannot upload to /sandbox/.local/share'
  assert_output --partial "ERROR: the saved state at /sandbox/.local/share/mine did not arrive whole in $n. The sandbox is removed and the copy stays"
  assert_file_matches "$MOCK_LOG" "^openshell sandbox delete $n\$"
  assert_not_exists "$OSHBX_TEST_SBOX/$n"
  assert_file_contains "$copy/notes" 'a session'
}

@test "sandbox-volumes: A failed restore removes the sandbox (The next run): oshbx runs again, creates the sandbox and puts the copy into it" {
  local d="$BATS_TEST_TMPDIR/proj" n
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  export MOCK_UPLOAD_FAIL='/sandbox/\.local/share$'
  run oshbx "$d" rebuild
  assert_equal 1 "$status"
  unset MOCK_UPLOAD_FAIL
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial "sandbox create: $n"
  assert_file_contains "$(mine)/notes" 'a session'
}

@test "sandbox-volumes: A failed restore removes the sandbox (A copy that doesn't arrive whole): the sandbox holds fewer files than the copy, so oshbx deletes it and stops with an error" {
  local d="$BATS_TEST_TMPDIR/proj" n
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  forget_calls
  export MOCK_UPLOAD_SKIP=notes
  run oshbx "$d" rebuild
  assert_equal 1 "$status"
  assert_output --partial "the saved state at /sandbox/.local/share/mine did not arrive whole in $n"
  assert_not_exists "$OSHBX_TEST_SBOX/$n"
  assert_file_contains "$(copy_of proj)/notes" 'a session'
}

@test "sandbox-volumes: A failed save keeps the last copy (The end of a session): oshbx prints a warning and goes on" {
  local d="$BATS_TEST_TMPDIR/proj" n
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  harness_binary a true
  echo later >"$(mine)/notes"
  export MOCK_DOWNLOAD_FAIL='/sandbox/\.local/share/mine$'
  run oshbx "$d"
  assert_success
  assert_output --partial "WARNING: the state of $n at /sandbox/.local/share/mine is not saved: the last copy stays"
  assert_file_contains "$(copy_of proj)/notes" 'a session'
}

@test "sandbox-volumes: A failed save keeps the last copy (Before a replacement): oshbx doesn't replace the sandbox, and exits with status 1" {
  local d="$BATS_TEST_TMPDIR/proj" n
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  forget_calls
  export MOCK_DOWNLOAD_FAIL='/sandbox/\.local/share/mine$'
  run oshbx "$d" rebuild
  assert_equal 1 "$status"
  assert_output --partial "not replacing $n: the save of what the plugins persist failed"
  assert_file_exists "$OSHBX_TEST_SBOX/$n"
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-volumes: An existing volume keeps its owner (The volume exists): oshbx neither creates it again nor changes its owner" {
  local d="$BATS_TEST_TMPDIR/proj" name vols="$OSHBX_TEST_SBOX/volumes"
  ready proj
  write_plugin mine <<'PLUGIN'
oshbx_mount shared-tools /mnt/tools
PLUGIN
  name="$(sb_name "$d")"
  mkdir -p -- "$vols"
  : >"$vols/shared-tools"
  run oshbx "$d" rebuild
  assert_success
  assert_not_called 'docker volume create.* shared-tools$'
  assert_not_called '^docker run --rm --user 0:0'
  assert_equal "$(mount_entry shared-tools /mnt/tools)" "$(mounts)"
  rm -- "$vols/shared-tools" "$OSHBX_TEST_SBOX/$name"
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" "^docker volume create --label openshell.ai/sandbox-attachable=true --label openshell.ai/sandbox-attachable-workspace=default shared-tools$"
}

@test "sandbox-volumes: Creation of a missing volume (A plugin mounts a volume): oshbx creates it with both labels and mounts it" {
  local d="$BATS_TEST_TMPDIR/proj"
  no_sandbox proj
  write_plugin mine <<'PLUGIN'
oshbx_mount shared-tools /mnt/tools
PLUGIN
  run oshbx "$d" rebuild
  assert_success
  assert_file_exists "$OSHBX_TEST_SBOX/volumes/shared-tools"
  assert_file_contains "$MOCK_LOG" '^docker volume create --label openshell.ai/sandbox-attachable=true --label openshell.ai/sandbox-attachable-workspace=default shared-tools$'
  assert_equal "$(mount_entry shared-tools /mnt/tools)" "$(mounts)"
  assert_not_called '^docker run --rm --user 0:0'
}

@test "sandbox-volumes: A mounted volume (Without write access): /mnt/tools is mounted read-only from shared-tools in the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj"
  no_sandbox proj
  write_plugin mine <<'PLUGIN'
oshbx_mount shared-tools /mnt/tools ro
PLUGIN
  run oshbx "$d" rebuild
  assert_success
  assert_equal "$(mount_entry shared-tools /mnt/tools true)" "$(mounts)"
}

@test "sandbox-volumes: Mounts go through the driver's configuration (The created sandbox): the call carries every declared volume with its directory and its read-only flag, and no checkout" {
  local d="$BATS_TEST_TMPDIR/proj" name
  no_sandbox proj
  write_plugin mine <<'PLUGIN'
oshbx_mount shared-tools /mnt/tools ro
oshbx_mount other-volume /mnt/other
PLUGIN
  write_plugin tool <<'PLUGIN'
oshbx_persist /sandbox/.local/state/tool
PLUGIN
  name="$(sb_name "$d")"
  run oshbx "$d" rebuild
  assert_success
  assert_equal "$(mount_entry shared-tools /mnt/tools true)
$(mount_entry other-volume /mnt/other)" "$(mounts)"
  assert_file_matches "$MOCK_LOG" "^openshell sandbox create --detach --from oshbx-sandbox --provider one --provider two --policy \\S+ --driver-config-json \\{\"docker\":\\{\"mounts\":\\[\\{\"type\":\"volume\",\"source\":\"shared-tools\",\"target\":\"/mnt/tools\",\"read_only\":true\\}\\S+ --name $name --annotation oshbx-repo=$(cd -- "$d" && pwd -P) --annotation oshbx-sync=/sandbox/proj$"
}

@test "sandbox-volumes: Mounts go through the driver's configuration (No plugin that mounts): the call goes without a configuration of the driver" {
  local d="$BATS_TEST_TMPDIR/proj"
  no_sandbox proj
  write_plugin tool <<'PLUGIN'
oshbx_persist /sandbox/.local/state/tool
PLUGIN
  run oshbx "$d" rebuild
  assert_success
  assert_file_matches "$MOCK_LOG" "^openshell sandbox create --detach --from oshbx-sandbox --provider one --provider two --policy \\S+ --name $(sb_name "$d") --annotation oshbx-repo=$(cd -- "$d" && pwd -P) --annotation oshbx-sync=/sandbox/proj$"
  assert_not_called '^docker volume'
}

@test "sandbox-volumes: Mounts go through the driver's configuration (The gateway refuses): oshbx prints what OpenShell said and the two ways out, and exits with status 1" {
  local d="$BATS_TEST_TMPDIR/proj"
  no_sandbox proj
  write_plugin mine <<'PLUGIN'
oshbx_mount shared-tools /mnt/tools
PLUGIN
  export MOCK_SANDBOX_CREATE_FAIL=1
  run oshbx "$d" rebuild
  assert_equal 1 "$status"
  assert_output --partial 'Error: mock openshell: cannot create the sandbox'
  assert_output --partial 'allow_driver_config = true in the configuration of the OpenShell gateway'
  assert_output --partial 'oshbx plugins disable mine'
}

@test "sandbox-volumes: A changed set of volumes replaces the sandbox (A plugin turned on): the sandbox is replaced at its next start, after its pull" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  write_plugin mine <<'PLUGIN'
oshbx_mount shared-tools /mnt/tools
PLUGIN
  edited "$d"
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial "==> sandbox layout, image, mount or policy changed: replacing $(sb_name "$d")"
  pulled_before_replaced
  assert_file_contains "$d/a" agent
  assert_equal "$(mount_entry shared-tools /mnt/tools)" "$(mounts)"
  sed_i 's|/mnt/tools$|/mnt/tools ro|' "$OSHBX_CFG/plugins/mine/plugin.sh"
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial "replacing $(sb_name "$d")"
  assert_equal "$(mount_entry shared-tools /mnt/tools true)" "$(mounts)"
  forget_calls
  run oshbx "$d"
  assert_success
  refute_output --partial 'replacing'
  assert_not_called 'openshell sandbox delete'
}
