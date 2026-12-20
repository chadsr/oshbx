#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

# Put a podman on PATH that fails when its first word is $1 and answers like the mock otherwise.
podman_failing() {
  mkdir -p -- "$BATS_TEST_TMPDIR/bin"
  {
    echo '#!/usr/bin/env bash'
    # shellcheck disable=SC2016  # the stub runs this
    echo '[[ "${1:-}" != "'"$1"'" ]] || { echo "Cannot connect to Podman" >&2; exit 1; }'
    printf 'exec "%s" "$@"\n' "$TESTS_DIR/bin/podman"
  } >"$BATS_TEST_TMPDIR/bin/podman"
  chmod +x "$BATS_TEST_TMPDIR/bin/podman"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

@test "diagnose: Every link is checked (All in place): each line says ok and the exit status is 0" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  run oshbx "$d" rebuild
  assert_success
  run oshbx "$d" diagnose
  assert_success
  assert_line 'ok    openshell CLI'
  assert_line 'ok    the OpenShell gateway'
  assert_line 'ok    docker'
  assert_line 'ok    profiles, as last set up'
  assert_line 'ok    provider one'
  assert_line 'ok    provider two'
  assert_line 'ok    harnesses: a'
  assert_line 'ok    image'
  assert_line 'ok    compute driver of the gateway: docker'
  assert_equal 9 "${#lines[@]}"
  assert_equal '' "$(grep -v '^ok    ' <<<"$output")"
}

@test "diagnose: Each failure names its fix (Links missing): a line for Docker and for the provider names its fix, and the exit status is 1" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  rm -- "$OSHBX_TEST_SBOX/provider-two"
  mkdir -p -- "$BATS_TEST_TMPDIR/bin"
  {
    echo '#!/usr/bin/env bash'
    # shellcheck disable=SC2016  # the stub runs this
    echo '[[ "${1:-}" != info ]] || { echo "Cannot connect to the Docker daemon" >&2; exit 1; }'
    printf 'exec "%s" "$@"\n' "$TESTS_DIR/bin/docker"
  } >"$BATS_TEST_TMPDIR/bin/docker"
  chmod +x "$BATS_TEST_TMPDIR/bin/docker"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  run oshbx "$d" diagnose
  assert_equal 1 "$status"
  assert_line 'FAIL  docker: is Docker running?'
  assert_line "FAIL  provider two: run 'oshbx setup'"
  assert_line 'ok    provider one'
  assert_line 'a link failed: fix it, then run oshbx diagnose again'
}

@test "diagnose: Every link is checked (Podman is not running): the line names its fix, and the exit status is 1" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  plugins_off docker
  use_bundled plugin podman
  export MOCK_GATEWAY_DRIVER=podman
  podman_failing info
  run oshbx "$d" diagnose
  assert_equal 1 "$status"
  assert_line "FAIL  podman: can Podman run a container? Run 'podman info' to see why"
  assert_line 'pending image: built at the next oshbx'
  assert_line 'a link failed: fix it, then run oshbx diagnose again'
  # With the image built, ask a container of it.
  run oshbx "$d" rebuild
  assert_success
  podman_failing run
  run oshbx "$d" diagnose
  assert_equal 1 "$status"
  assert_line "FAIL  podman: can Podman run a container? Run 'podman run --rm --network none oshbx-sandbox true' to see why"
  assert_line 'ok    image'
}

@test "diagnose: Every link is checked (Another compute driver on the gateway): oshbx prints a line that names the two and their fix, and the exit status is 1" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  export MOCK_GATEWAY_DRIVER=podman
  run oshbx "$d" diagnose
  assert_equal 1 "$status"
  assert_line "FAIL  compute driver of the gateway: the gateway runs podman, and plugins/docker is for docker: set compute_driver = \"docker\" in gateway.toml, or switch plugins (run 'oshbx plugins disable docker', then 'oshbx plugins enable <plugin>')"
  assert_line 'a link failed: fix it, then run oshbx diagnose again'
}

@test "diagnose: Every link is checked (The gateway does not say): oshbx prints a line that says so, and it is no failure" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  export MOCK_GATEWAY_INFO_FAIL=1
  run oshbx "$d" diagnose
  assert_success
  assert_line 'ok    compute driver of the gateway: not checked, the gateway does not say which one it runs'
  refute_output --partial 'FAIL'
  # Names alone answer nothing either.
  unset MOCK_GATEWAY_INFO_FAIL
  export MOCK_GATEWAY_DRIVER='docker podman'
  run oshbx "$d" diagnose
  assert_success
  assert_line 'ok    compute driver of the gateway: not checked, the gateway does not say which one it runs'
}

@test "diagnose: It goes on after a failure (The CLI is missing): the other links are still checked and reported" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  command() {
    [[ "$*" != "-v openshell" ]] || return 1
    builtin command "$@"
  }
  openshell() { return 127; }
  export -f command openshell
  run oshbx "$d" diagnose
  assert_equal 1 "$status"
  assert_line 'FAIL  openshell CLI: install the OpenShell CLI (the README of oshbx names what it needs on the host)'
  assert_line 'FAIL  the OpenShell gateway: is the gateway running? systemctl --user status openshell-gateway, or brew services list on macOS'
  assert_line 'ok    docker'
  assert_line 'ok    profiles, as last set up'
  assert_line "FAIL  provider one: run 'oshbx setup'"
  assert_line "FAIL  provider two: run 'oshbx setup'"
  assert_line 'ok    harnesses: a'
  assert_line 'pending image: built at the next oshbx'
}

@test "diagnose: The profiles (Changed since the setup): oshbx diagnose fails on the profiles and says to run oshbx setup" {
  local d="$BATS_TEST_TMPDIR/proj" cfg="$XDG_CONFIG_HOME/openshell/profiles"
  ready proj
  printf 'id: one\nenv_vars: [A_KEY]\n' >"$cfg/one.yaml"
  run oshbx "$d" diagnose
  assert_equal 1 "$status"
  assert_line "FAIL  profiles: run 'oshbx setup'"
}

@test "diagnose: The profiles (No profile): oshbx diagnose fails on the profiles, gives the directory and says to turn on a plugin" {
  local d="$BATS_TEST_TMPDIR/proj" cfg="$XDG_CONFIG_HOME/openshell/profiles"
  ready proj
  rm -- "$cfg/one.yaml" "$cfg/two.yaml"
  run oshbx "$d" diagnose
  assert_equal 1 "$status"
  assert_line "FAIL  profiles: none in ${cfg}; turn on a plugin that brings one with 'oshbx plugins enable <provider>' or copy a profile there, and run 'oshbx setup'"
}

@test "diagnose: The profiles (A profile of a plugin): the provider of the plugin is checked, and no profile is missing" {
  local d="$BATS_TEST_TMPDIR/proj" cfg="$XDG_CONFIG_HOME/openshell/profiles"
  ready proj
  rm -- "$cfg/one.yaml" "$cfg/two.yaml"
  use_bundled plugin anthropic
  write_plugin pass <<'PLUGIN'
pass_credential() { echo from-pass; }
PLUGIN
  MOCK_PROFILES=import oshbx "$d" setup
  run oshbx "$d" diagnose
  assert_success
  assert_line 'ok    profiles, as last set up'
  assert_line 'ok    provider anthropic'
  refute_output --partial 'provider one'
  refute_output --partial 'provider two'
}

@test "diagnose: A missing image is pending (No image yet): the image line says it is pending, and that line is no failure" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  run oshbx "$d" diagnose
  assert_success
  assert_line 'pending image: built at the next oshbx'
  refute_output --partial 'FAIL'
  refute_output --partial 'a link failed'
}

@test "diagnose: No harness on (None on): it reports the failure, says to run oshbx plugins enable, and the exit status is 1" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  plugins_off a docker
  rm -rf -- "$OSHBX_CFG/plugins"
  run oshbx "$d" diagnose
  assert_equal 1 "$status"
  assert_line "FAIL  harness: none is on; run 'oshbx plugins enable <harness>'"
  refute_output --partial 'ok    harnesses'
}

@test "diagnose: No credential in the output (A set-up machine): the output does not contain the value a plugin holds" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  write_plugin mine <<'PLUGIN'
mine_credential() { echo s3cret-value; }
mine_diagnose() { link "the credential of mine" "unlock the store" test -n "$(mine_credential)" || DIAG_FAILED=1; }
PLUGIN
  run oshbx "$d" diagnose
  assert_success
  assert_line 'ok    the credential of mine'
  refute_output --partial s3cret-value
}

@test "diagnose: The checks of plugins (A plugin's link): a failure a plugin reports ends oshbx diagnose with status 1" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  write_plugin mine <<'PLUGIN'
mine_diagnose() { link "the tool of mine" "install it, the page of mine says how" command -v tool-of-mine || DIAG_FAILED=1; }
PLUGIN
  run oshbx "$d" diagnose
  assert_equal 1 "$status"
  assert_line 'FAIL  the tool of mine: install it, the page of mine says how'
  assert_line 'a link failed: fix it, then run oshbx diagnose again'
  harness_binary tool-of-mine 'true'
  run oshbx "$d" diagnose
  assert_success
  assert_line 'ok    the tool of mine'
}

# The gateway plugin on and set up, with a curl that exits 0 once GATEWAY_UP is set.
docker_mcp_set_up() {
  local d="$1"
  ready proj
  use_bundled plugin docker-mcp
  write_plugin pass <<'PLUGIN'
pass_credential() { echo from-pass; }
PLUGIN
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary curl '[[ "$*" == "-fsS -m 2 http://127.0.0.1:8811/health" && -n "${GATEWAY_UP:-}" ]]'
  MOCK_PROFILES=import oshbx "$d" setup
}

@test "diagnose: The gateway check of docker-mcp (The gateway is down): the line names its remedy, and the exit status is 1" {
  local d="$BATS_TEST_TMPDIR/proj"
  docker_mcp_set_up "$d"
  run oshbx "$d" diagnose
  assert_equal 1 "$status"
  assert_line 'FAIL  Docker MCP gateway: nothing answers on port 8811 of the host; run the gateway as the README says'
  assert_line 'a link failed: fix it, then run oshbx diagnose again'
}

@test "diagnose: The gateway check of docker-mcp (The gateway is up): the line says ok, and this check is no failure" {
  local d="$BATS_TEST_TMPDIR/proj"
  docker_mcp_set_up "$d"
  export GATEWAY_UP=1
  run oshbx "$d" diagnose
  assert_success
  assert_line 'ok    Docker MCP gateway'
  refute_output --partial FAIL
}

@test "diagnose: README start here: on a machine never set up, oshbx setup then oshbx diagnose ends with every link ok" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  rm -f -- "$OSHBX_TEST_SBOX"/provider-* "$OSHBX_STATE_DIR/profiles.sha256"
  export MOCK_PROFILES=known
  run oshbx "$d" setup
  assert_success
  assert_output --partial '==> provider create: one'
  run oshbx "$d" diagnose
  assert_success
  assert_line 'ok    profiles, as last set up'
  assert_line 'ok    provider one'
  assert_line 'ok    provider two'
  refute_output --partial 'FAIL'
}
