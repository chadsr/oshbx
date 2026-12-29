#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'

# A reboot empties $XDG_RUNTIME_DIR, and OpenShell 0.1.14 doesn't make the directory of a sandbox again at a start.
@test "sandbox-lifecycle: The runtime directory of a sandbox (The directory is gone): oshbx makes it before the start, and the sandbox starts" {
  local rt="${XDG_RUNTIME_DIR:?}/os-s" id
  [[ -d "$rt" ]] || fail "OpenShell keeps no runtime state under $rt, so this test says nothing"
  id="$(openshell sandbox get "$NAME" | awk '/Id:/{print $2; exit}')"
  [[ "$id" =~ ^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$ ]] || fail "no id in: $(openshell sandbox get "$NAME")"
  oshbx "$REPO" stop
  mv "$rt/s/$id" "$BATS_TEST_TMPDIR/aside"
  run oshbx "$REPO" pull
  assert_success
  sandbox_up
}
