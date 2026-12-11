#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

no_sandbox() {
  ready "$1"
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$BATS_TEST_TMPDIR/$1")"
}
@test "sandbox-volumes: A persisted volume — The sessions and the history — the sandbox mounts <sandbox>-data and <sandbox>-state where the agent persists them, read-write" {
  local d="$BATS_TEST_TMPDIR/proj" name
  no_sandbox proj
  cat >>"$OSHBX_CFG/agents/a/plugin.sh" <<'PLUGIN'
oshbx_persist /sandbox/.local/share/opencode data
oshbx_persist /sandbox/.local/state/opencode state
PLUGIN
  name="$(sb_name "$d")"
  run oshbx "$d" rebuild
  assert_success
  assert_equal "$(mount_entry "$name-data" /sandbox/.local/share/opencode)
$(mount_entry "$name-state" /sandbox/.local/state/opencode)
$(checkout_mount "$d")" "$(mounts)"
  assert_equal 2 "$(grep -c -E "^docker run .* --entrypoint /bin/chown -v $name-(data|state):/v " "$MOCK_LOG")"
}

@test "sandbox-volumes: An existing volume keeps its owner — The volume exists — oshbx neither creates it again nor changes its owner" {
  local d="$BATS_TEST_TMPDIR/proj" name vols="$OSHBX_TEST_SBOX/volumes"
  ready proj
  write_plugin mine <<'PLUGIN'
oshbx_persist /sandbox/data data
PLUGIN
  name="$(sb_name "$d")"
  mkdir -p -- "$vols"
  : >"$vols/$name-data"
  run oshbx "$d" rebuild
  assert_success
  assert_not_called "docker volume create.* $name-data\$"
  assert_not_called '^docker run --rm --user 0:0'
  assert_equal "$(mount_entry "$name-data" /sandbox/data)
$(checkout_mount "$d")" "$(mounts)"
  rm -- "$vols/$name-data" "$OSHBX_TEST_SBOX/$name"
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" "^docker volume create --label openshell.ai/sandbox-attachable=true --label openshell.ai/sandbox-attachable-workspace=default $name-data$"
  assert_file_contains "$MOCK_LOG" " --entrypoint /bin/chown -v $name-data:/v oshbx-sandbox 1000:1000 /v$"
}

@test "sandbox-volumes: A missing volume is created — A plugin mounts a volume — oshbx creates it with both labels and mounts it" {
  local d="$BATS_TEST_TMPDIR/proj"
  no_sandbox proj
  write_plugin mine <<'PLUGIN'
oshbx_mount shared-tools /mnt/tools
PLUGIN
  run oshbx "$d" rebuild
  assert_success
  assert_file_exists "$OSHBX_TEST_SBOX/volumes/shared-tools"
  assert_file_contains "$MOCK_LOG" '^docker volume create --label openshell.ai/sandbox-attachable=true --label openshell.ai/sandbox-attachable-workspace=default shared-tools$'
  assert_equal "$(mount_entry shared-tools /mnt/tools)
$(checkout_mount "$d")" "$(mounts)"
  assert_not_called '^docker run --rm --user 0:0'
}

@test "sandbox-volumes: The owner of a new persisted volume — User 1000 — the volume is changed to 1000:1000, by a container with no network, a read-only root and only the capability to change owners" {
  local d="$BATS_TEST_TMPDIR/proj" name
  no_sandbox proj
  write_plugin mine <<'PLUGIN'
oshbx_persist /sandbox/data data
PLUGIN
  name="$(sb_name "$d")"
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" "^docker run --rm --user 0:0 --cap-drop ALL --cap-add CHOWN --network none --read-only --security-opt no-new-privileges:true --entrypoint /bin/chown -v $name-data:/v oshbx-sandbox 1000:1000 /v$"
  rm -- "$OSHBX_TEST_SBOX/$name" "$OSHBX_TEST_SBOX/volumes/$name-data"
  export MOCK_IMAGE_USER=4242
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" " --entrypoint /bin/chown -v $name-data:/v oshbx-sandbox 4242:4242 /v$"
  rm -- "$OSHBX_TEST_SBOX/$name" "$OSHBX_TEST_SBOX/volumes/$name-data"
  export MOCK_CHOWN_FAIL=1
  forget_calls
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "cannot make the volume $name-data the property of user 4242:4242: is /bin/chown in the image?"
  assert_not_called 'openshell sandbox create'
}

@test "sandbox-volumes: A mounted volume — Read-only — /mnt/tools is mounted read-only from shared-tools in the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj"
  no_sandbox proj
  write_plugin mine <<'PLUGIN'
oshbx_mount shared-tools /mnt/tools ro
PLUGIN
  run oshbx "$d" rebuild
  assert_success
  assert_equal "$(mount_entry shared-tools /mnt/tools true)
$(checkout_mount "$d")" "$(mounts)"
}

@test "sandbox-volumes: Mounts go through the driver's configuration — The created sandbox — the call carries every declared volume with its directory and its read-only flag" {
  local d="$BATS_TEST_TMPDIR/proj" name
  no_sandbox proj
  write_plugin mine <<'PLUGIN'
oshbx_mount shared-tools /mnt/tools ro
oshbx_mount other-volume /mnt/other
PLUGIN
  write_plugin tool <<'PLUGIN'
oshbx_persist /sandbox/data data
oshbx_persist /sandbox/.local/state/tool state
PLUGIN
  name="$(sb_name "$d")"
  run oshbx "$d" rebuild
  assert_success
  assert_equal "$(mount_entry shared-tools /mnt/tools true)
$(mount_entry other-volume /mnt/other)
$(mount_entry "$name-data" /sandbox/data)
$(mount_entry "$name-state" /sandbox/.local/state/tool)
$(checkout_mount "$d")" "$(mounts)"
  assert_file_matches "$MOCK_LOG" "^openshell sandbox create --detach --from oshbx-sandbox --provider one --provider two --policy \\S+ --driver-config-json \\{\"docker\":\\{\"mounts\":\\[\\{\"type\":\"volume\",\"source\":\"shared-tools\",\"target\":\"/mnt/tools\",\"read_only\":true\\}\\S+ --name $name --annotation oshbx-repo=$(cd -- "$d" && pwd -P) --annotation oshbx-sync=/sandbox/proj$"
}

@test "sandbox-volumes: A changed set of volumes replaces the sandbox — A plugin turned on — the sandbox is replaced at its next start, after its pull" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  agent_binary a 'true'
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
  assert_equal "$(mount_entry shared-tools /mnt/tools)
$(checkout_mount "$d")" "$(mounts)"
  sed -i 's|/mnt/tools$|/mnt/tools ro|' "$OSHBX_CFG/plugins/mine/plugin.sh"
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial "replacing $(sb_name "$d")"
  assert_equal "$(mount_entry shared-tools /mnt/tools true)
$(checkout_mount "$d")" "$(mounts)"
  forget_calls
  run oshbx "$d"
  assert_success
  refute_output --partial 'replacing'
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-volumes: Mounts go through the driver's configuration — The README — allow_driver_config = true is named" {
  local readme="$ROOT/README.md"
  assert_file_contains "$readme" 'allow_driver_config = true'
  assert_file_contains "$readme" 'configuration of the gateway'
  assert_file_contains "$readme" 'gateway.toml'
}

@test "sandbox-volumes: The volumes of the synced directories — A new sandbox — a volume left over from a former sandbox is removed and made anew, and one an agent persists is kept" {
  local d="$BATS_TEST_TMPDIR/proj" name vols="$OSHBX_TEST_SBOX/volumes"
  no_sandbox proj
  write_plugin mine <<'PLUGIN'
oshbx_persist /sandbox/data data
PLUGIN
  name="$(sb_name "$d")"
  mkdir -p -- "$vols"
  : >"$vols/$name-checkout"
  : >"$vols/$name-data"
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" "^docker volume rm $name-checkout$"
  assert_file_contains "$MOCK_LOG" "^docker volume create --label openshell.ai/sandbox-attachable=true --label openshell.ai/sandbox-attachable-workspace=default $name-checkout$"
  assert_not_called "docker volume rm $name-data"
  assert_not_called "docker volume create.* $name-data"
}

@test "sandbox-volumes: The volumes of the synced directories — The container of the former sandbox — oshbx waits for the volume to come free, and makes it anew" {
  local d="$BATS_TEST_TMPDIR/proj" n
  ready proj
  agent_binary a 'true'
  run oshbx "$d"
  assert_success
  n="$(sb_name "$d")"
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  export MOCK_VOLUME_RM_FAIL_ONCE="$n-checkout"
  forget_calls
  run oshbx "$d"
  assert_success
  run grep -c "^docker volume rm $n-checkout\$" "$MOCK_LOG"
  assert_output 2
  assert_file_exists "$OSHBX_TEST_SBOX/volumes/$n-checkout"
  assert_file_contains "$MOCK_LOG" "^docker volume create --label openshell.ai/sandbox-attachable=true --label openshell.ai/sandbox-attachable-workspace=default $n-checkout$"
}
