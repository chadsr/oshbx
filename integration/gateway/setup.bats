#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'

# The world with docker-mcp on and its profile set up.
gateway_profile() {
  # A copy of the plugin under an id of its own: the second test sets up again what the first removed.
  MCP_PROFILE="${PROVIDER}-gateway"
  cp -R -- "$ROOT/plugins/docker-mcp" "$OSHBX_CFG/plugins/docker-mcp"
  sed_i "s/^id: .*/id: $MCP_PROFILE/" "$OSHBX_CFG/plugins/docker-mcp/profile.yaml"
  plugins_on docker-mcp "$@"
  oshbx "$REPO" setup >/dev/null
}

@test "docker-mcp: The profile of the Docker MCP Gateway comes with the plugin (The plugin turned off after a setup): disabling the plugin removes the provider and the profile from OpenShell" {
  gateway_profile
  openshell provider get "$MCP_PROFILE" >/dev/null
  run oshbx "$REPO" plugins disable docker-mcp
  assert_success
  assert_output --partial "removed the provider ${MCP_PROFILE} and the credential it held, which isn't printed"
  run openshell provider get "$MCP_PROFILE"
  assert_failure
  run openshell profile describe "$MCP_PROFILE" --global
  assert_failure
}

@test "docker-mcp: The profile of the Docker MCP Gateway comes with the plugin (A credential hook that can't read): a hook that exits with 2 stops oshbx setup and leaves the token the provider had" {
  local store="$SCRATCH/store-dir"
  mkdir -p -- "$store"
  write_plugin mine <<PLUGIN
mine_credential() {
  if [[ -e "$SCRATCH/locked" ]]; then echo "the store is locked" >&2; return 2; fi
  printf '%s\\n' tok
}
PLUGIN
  gateway_profile mine
  oshbx "$REPO" plugins credential default mine >/dev/null
  oshbx "$REPO" setup >/dev/null
  openshell provider get "$MCP_PROFILE" >/dev/null
  touch "$SCRATCH/locked"
  run oshbx "$REPO" setup
  assert_failure
  assert_output --partial "the plugin mine can't read MCP_GATEWAY_AUTH_TOKEN for profile ${MCP_PROFILE}: do what it printed above, then run 'oshbx setup' again"
  # The provider of the first setup is there as it was.
  openshell provider get "$MCP_PROFILE" >/dev/null
  openshell profile describe "$MCP_PROFILE" --global >/dev/null
}
