#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'

# The gateway of Docker MCP runs in one container for the file, on port 8811, which its profile names.
GATEWAY_IMAGE=docker/mcp-gateway
GATEWAY_PORT=8811
TOKEN=tok
GATEWAY="oshbx-mcp-gateway-$$"
# The tools of the gateway start the servers of its catalog as containers, through the socket of the driver.
DRIVER_SOCKET=/var/run/docker.sock
[[ "$DRIVER" != podman ]] || DRIVER_SOCKET="${XDG_RUNTIME_DIR:-/run/user/$UID}/podman/podman.sock"
NINE='mcp-find|mcp-add|mcp-remove|code-mode|mcp-exec|mcp-config-set|mcp-create-profile|mcp-activate-profile|find-tools'

# The entry that denies a tool of the gateway itself, as a user writes it in a drop-in.
# Its binaries are bash, which is the probe: OpenShell applies a deny only to the binaries the entry lists.
gateway_tools_entry() {
  cat <<'YAML'
  docker_mcp_gateway_tools:
    name: A tool the gateway adds to itself
    binaries:
      - path: /bin/bash
    endpoints:
      - host: host.openshell.internal
        port: 8811
        path: /mcp
        protocol: mcp
        enforcement: enforce
        mcp:
          allow_all_known_mcp_methods: true
          versions: ['2025-03-26', '2025-06-18', '2025-11-25', '2026-07-28']
        deny_rules:
          - method: tools/call
            tool: {any: [mcp-add]}
YAML
}

setup_file() {
  real_tools
  "$DRIVER" image inspect "$GATEWAY_IMAGE" >/dev/null 2>&1 ||
    fail "this file needs the image of the gateway: run '$DRIVER pull $GATEWAY_IMAGE' first"
  # The tests of the file run in parallel and the profile refers to one port. The file gets one gateway.

  # The command of the image itself ends in run: what follows are the arguments of run.
  # Without a list of servers: a gateway started with one lists none of the tools it adds to itself.
  "$DRIVER" run -d --name "$GATEWAY" -p "${GATEWAY_PORT}:${GATEWAY_PORT}" -e "MCP_GATEWAY_AUTH_TOKEN=$TOKEN" \
    -v "$DRIVER_SOCKET:/var/run/docker.sock" "$GATEWAY_IMAGE" --transport streaming --port "$GATEWAY_PORT" >/dev/null
  gateway_ready || {
    gateway_down
    return 1
  }
}

teardown_file() { gateway_down; }

# A stop before the removal, so that the gateway shuts the servers it started down itself.
gateway_down() {
  "$DRIVER" stop "$GATEWAY" >/dev/null 2>&1 || true
  "$DRIVER" rm -f "$GATEWAY" >/dev/null 2>&1 || true
}

# The world with docker-mcp on, and a sandbox that connects to the gateway of the file.
setup() {
  world gateway
  cp -- "$TESTS_DIR/../integration/gateway/mcp-probe.sh" "$REPO/mcp-probe.sh"
  git -C "$REPO" add -A
  git -C "$REPO" commit -qm probe
  # A copy of the plugin, with an id of its own as the stub has: the tests run in parallel, on one gateway.
  cp -R -- "$ROOT/plugins/docker-mcp" "$OSHBX_CFG/plugins/docker-mcp"
  MCP_PROFILE="${PROVIDER}-gateway"
  sed_i "s/^id: .*/id: $MCP_PROFILE/" "$OSHBX_CFG/plugins/docker-mcp/profile.yaml"
  # The profile admits the binaries of three agents. The probe is bash.
  sed_i 's|^binaries: .*|binaries: [/bin/bash]|' "$OSHBX_CFG/plugins/docker-mcp/profile.yaml"
  # from= skips the layer of docker-mcp: built, it would replace the image under the sandboxes of the other tests.
  echo 'from=oshbx-sandbox' >>"$OSHBX_CFG/config"
  plugins_on docker-mcp
  oshbx "$REPO" setup >/dev/null
}

gateway_ready() {
  local i
  for ((i = 0; i < 60; i++)); do
    curl -fsS -o /dev/null --max-time 2 "http://127.0.0.1:${GATEWAY_PORT}/health" 2>/dev/null && return 0
    sleep 1
  done
  "$DRIVER" logs "$GATEWAY" >&2
  fail "the gateway doesn't answer on port $GATEWAY_PORT"
}

# Run the probe in the sandbox. It speaks to the gateway as the agent's binary does, through the policy.
probe() { in_sandbox bash "$TARGET/mcp-probe.sh" "http://host.openshell.internal:${GATEWAY_PORT}/mcp" "$TOKEN" "$@"; }

# A sandbox made after the policy changed, without a rebuild of the images: discard, then a session.
sandbox_anew() {
  oshbx "$REPO" discard >/dev/null
  sandbox_up
}

teardown() {
  # The gateway doesn't delete a provider that a sandbox still uses.
  [[ -z "${MCP_PROFILE:-}" ]] || {
    openshell sandbox delete "$NAME" >/dev/null 2>&1 || true
    openshell provider delete "$MCP_PROFILE" >/dev/null 2>&1 || true
    openshell profile delete "$MCP_PROFILE" --global >/dev/null 2>&1 || true
  }
  teardown_world
}

@test "docker-mcp: The tools of the gateway itself (The tools of the gateway denied): without the drop-in the sandbox lists mcp-add, and with it the call of mcp-add is refused and mcp-find passes" {
  sandbox_up
  run probe list
  assert_success
  assert_output --partial 'status 200'
  assert_line --regexp "^($NINE)$"
  # The entry, as a drop-in of the user's.
  gateway_tools_entry | write_drop_in docker-mcp gateway-tools.yaml
  sandbox_anew
  run probe call mcp-add
  assert_success
  refute_output --partial 'status 200'
  # A tool of the gateway that the entry doesn't name.
  run probe call mcp-find 'query="oshbx"'
  assert_success
  assert_output --partial 'status 200'
}

@test "docker-mcp: The tools of the gateway itself (The tools of the gateway denied): a call from the sandbox without an Origin header passes the gateway, as a harness calls" {
  sandbox_up
  run probe list
  assert_success
  assert_output --partial 'status 200'
}
