#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

bundled_plugins() {
  ready proj
  local p
  for p; do use_bundled plugin "$p"; done
}
pass_profile() {
  configured proj
  cat >"$XDG_CONFIG_HOME/openshell/profiles/two.yaml" <<'YAML'
id: two
credentials:
  - name: api_key
    env_vars: [ZAI_CODING_PLAN_API_KEY]
    required: true
YAML
  use_bundled plugin pass
  export MOCK_PROFILES=import
}
pass_entry() {
  mkdir -p -- "$1/openshell"
  : >"$1/openshell/ZAI_CODING_PLAN_API_KEY.gpg"
}

@test "bundled-plugins: The README of a bundled plugin (Needs and declarations): each README names what the plugin needs on the host and in the sandbox, and what it declares" {
  local dir readme label
  for dir in "$ROOT"/plugins/*/; do
    readme="${dir}README.md"
    assert_file_exists "$readme"
    for label in 'Needs on the host' 'Needs in the sandbox' Declares; do
      assert_file_contains "$readme" "**$label:**"
    done
  done
}

@test "bundled-plugins: The mise layer (The check): mise --version ran in the final image, with no network" {
  local d="$BATS_TEST_TMPDIR/proj"
  bundled_plugins mise
  agent_binary a 'true'
  run oshbx "$d"
  assert_success
  assert_file_matches "$OSHBX_CFG/plugins/mise/image/Dockerfile" '^COPY .* /usr/local/bin/mise$'
  assert_file_matches "$OSHBX_CFG/plugins/mise/image/Dockerfile" '^COPY mise.sh /etc/profile.d/mise.sh$'
  assert_file_contains "$MOCK_LOG" '^docker run --rm --network none oshbx-sandbox mise --version$'
  awk '/^docker build .* -t oshbx-sandbox /{b = 1} /^docker run --rm --network none oshbx-sandbox mise --version$/{ok = b}
      END{exit !ok}' "$MOCK_LOG"
}

@test "bundled-plugins: The tools of a repository (A repository with a config): mise trust && mise install ran in the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a mise.toml
  use_bundled plugin mise
  run oshbx "$d" push
  assert_success
  assert_file_contains "$MOCK_LOG" '^mise trust$'
  assert_file_contains "$MOCK_LOG" '^mise install$'
}

@test "bundled-plugins: The tools of a repository (No config): nothing of the kind runs" {
  local d="$BATS_TEST_TMPDIR/proj"
  bundled_plugins mise
  run oshbx "$d" push
  assert_success
  assert_not_called '^mise '
  for mise_toml in .mise.toml .mise/config.toml .config/mise.toml; do
    mkdir -p -- "$d/$(dirname -- "$mise_toml")"
    printf '[tools]\n' >"$d/$mise_toml"
    forget_calls
    run oshbx "$d" push
    assert_success
    assert_file_contains "$MOCK_LOG" '^mise install$'
    rm -f -- "$d/$mise_toml"
  done
}

@test "bundled-plugins: The tools of a repository (It fails): oshbx warns, says to run mise install inside the sandbox, and the push goes on" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a mise.toml
  use_bundled plugin mise
  export MOCK_MISE_FAIL=1
  run oshbx "$d" push
  assert_success
  assert_output --partial "WARNING: could not install the tools of the repository with mise; run 'mise install' inside the sandbox"
  assert_output --partial 'pushed: main at '
}

@test "bundled-plugins: The download hosts (The hosts): every host of the plugin's network.yaml is in the policy of the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" hosts
  bundled_plugins mise
  agent_binary a 'true'
  run oshbx "$d"
  assert_success
  hosts="$(grep -E '^ *- host: ' "$OSHBX_CFG/plugins/mise/network.yaml" | sed -E 's/^ *- host: //' | LC_ALL=C sort)"
  assert_equal "$hosts" "$(grep -E '^ *- host: ' "$(assembled_policy)" | sed -E 's/^ *- host: //' | LC_ALL=C sort)"
}

@test "bundled-plugins: The download hosts (A mirror): the policy holds the mirror and none of the hosts the file came with" {
  local d="$BATS_TEST_TMPDIR/proj" mine="$OSHBX_CFG/plugins/mise/network.yaml"
  bundled_plugins mise
  agent_binary a 'true'
  printf '  mise_tools:\n    name: a mirror of our own\n    endpoints:\n      - host: packages.example.org\n' >"$mine"
  run oshbx "$d"
  assert_success
  assert_equal 'packages.example.org' "$(grep -E '^ *- host: ' "$(assembled_policy)" | sed -E 's/^ *- host: //')"
}

@test "bundled-plugins: The openspec layer (The binary runs): openspec --version ran in the final image, with no network, and with telemetry off" {
  local d="$BATS_TEST_TMPDIR/proj"
  bundled_plugins openspec
  agent_binary a 'true'
  run oshbx "$d"
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker run --rm --network none oshbx-sandbox openspec --version$'
  assert_file_matches "$OSHBX_CFG/plugins/openspec/image/Dockerfile" '^ENV OPENSPEC_TELEMETRY=0$'
  assert_file_matches "$OSHBX_CFG/plugins/openspec/image/Dockerfile" '^COPY profile.sh /etc/profile.d/openspec.sh$'
}

@test "bundled-plugins: The store a repository declares (A declared store): the store is pushed to /sandbox/openspec-store-ID and registered in the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" store="$BATS_TEST_TMPDIR/store" n target=/sandbox/openspec-store-team
  ready proj a
  mkdir -p -- "$d/openspec"
  printf 'store: team\n' >"$d/openspec/config.yaml"
  git init -q -b main "$store"
  printf 'a spec\n' >"$store/s.md"
  git -C "$store" add s.md
  git -C "$store" commit -qm init
  use_bundled plugin openspec
  export MOCK_OPENSPEC_OUT="{\"root\":{\"source\":\"declared\",\"store_id\":\"team\",\"path\":\"$store\"}}"
  n="$(sb_name "$d")"
  run oshbx "$d" push
  assert_success
  assert_file_contains "$MOCK_LOG" '^openspec context --json$'
  assert_output --regexp "push .* -> ${n}:$target"
  assert_file_contains "$OSHBX_TEST_ROOT/openspec-store-team/s.md" 'a spec'
  assert_file_contains "$OSHBX_STATE_DIR/$n.openspec-team.env" "^target=$target\$"
  assert_file_contains "$MOCK_LOG" "^openshell sandbox exec --no-login-shell $(sb_name "$d") -- openspec store register $target\$"
}

@test "bundled-plugins: The store a repository declares (A repository with specs of its own): no extra checkout is declared for it" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  mkdir -p -- "$d/openspec/specs"
  printf 'schema: 1\n' >"$d/openspec/config.yaml"
  use_bundled plugin openspec
  run oshbx "$d" push
  assert_success
  assert_not_called '^openspec context'
  assert_not_called 'openshell sandbox upload .* /sandbox/openspec'
  assert_not_called '^openspec store register'
  assert_not_exists "$OSHBX_TEST_ROOT/openspec-store"
}

@test "bundled-plugins: The openspec configuration goes in (The configuration of the host): a copy of it is in the sandbox, and a file the agent planted there before is gone" {
  local d="$BATS_TEST_TMPDIR/proj" cfg="$XDG_CONFIG_HOME/openspec" sb_cfg="$OSHBX_TEST_ROOT/.config/openspec"
  bundled_plugins openspec
  mkdir -p -- "$cfg/rules" "$sb_cfg/rules"
  printf 'schema: 1\n' >"$cfg/config.yaml"
  printf '# own\n' >"$cfg/rules/own.md"
  printf 'planted\n' >"$sb_cfg/rules/planted.md"
  run oshbx "$d" push
  assert_success
  assert_file_contains "$sb_cfg/config.yaml" 'schema: 1'
  assert_file_contains "$sb_cfg/rules/own.md" '# own'
  assert_not_exists "$sb_cfg/rules/planted.md"
}

@test "bundled-plugins: A repository chooses its stores (The README says so): it says that a repository chooses which stores are synced, and to open a repository only when it is trusted with that" {
  local readme="$ROOT/plugins/openspec/README.md"
  assert_file_matches "$readme" '(repository|repo) chooses which'
  assert_file_matches "$readme" 'only when you trust it'
}

@test "bundled-plugins: The credentials in pass (An entry no plugin names): its value comes from pass show openshell/NAME" {
  local d="$BATS_TEST_TMPDIR/proj"
  pass_profile
  pass_entry "$HOME/.password-store"
  export MOCK_PASS_TOKEN=t0k3n
  run oshbx "$d" setup
  assert_success
  assert_file_contains "$MOCK_LOG" '^pass show openshell/ZAI_CODING_PLAN_API_KEY$'
  awk '/^openshell provider (create|update)/{p = 1} p && /^  ZAI_CODING_PLAN_API_KEY=t0k3n$/{ok = 1} END{exit !ok}' "$MOCK_LOG"
  run grep t0k3n "$MOCK_LOG"
  assert_output '  ZAI_CODING_PLAN_API_KEY=t0k3n'
  pass_entry "$BATS_TEST_TMPDIR/store"
  export PASSWORD_STORE_DIR="$BATS_TEST_TMPDIR/store"
  rm -- "$HOME/.password-store/openshell/ZAI_CODING_PLAN_API_KEY.gpg"
  forget_calls
  run oshbx "$d" setup
  assert_success
  assert_file_contains "$MOCK_LOG" '^pass show openshell/ZAI_CODING_PLAN_API_KEY$'
}

@test "bundled-plugins: The credentials in pass (A missing entry): the setup stops and names pass insert openshell/NAME" {
  local d="$BATS_TEST_TMPDIR/proj"
  pass_profile
  mkdir -p -- "$HOME/.password-store/openshell"
  run oshbx "$d" setup
  assert_equal 1 "$status"
  assert_output --partial 'ERROR: missing pass entry openshell/ZAI_CODING_PLAN_API_KEY (profile two); add it with: pass insert openshell/ZAI_CODING_PLAN_API_KEY'
  assert_not_called '^pass show'
  assert_not_called 'provider create --name two'
  assert_not_exists "$OSHBX_STATE_DIR/profiles.sha256"
}

@test "bundled-plugins: The credentials in pass (pass cannot show it): the setup stops and says that pass cannot show the entry" {
  local d="$BATS_TEST_TMPDIR/proj"
  pass_profile
  pass_entry "$HOME/.password-store"
  export MOCK_PASS_RC=2
  run oshbx "$d" setup
  assert_equal 1 "$status"
  assert_output --partial 'ERROR: pass cannot show openshell/ZAI_CODING_PLAN_API_KEY'
  assert_not_called 'provider create --name two'
  assert_not_exists "$OSHBX_STATE_DIR/profiles.sha256"
}

@test "bundled-plugins: The skills of the host (Skills go in): a copy of the host's skills is at /sandbox/.agents/skills, a skill the agent planted there before is gone, and a link lands under its own name" {
  local d="$BATS_TEST_TMPDIR/proj" skills="$HOME/.agents/skills" sb_skills="$OSHBX_TEST_ROOT/.agents/skills"
  bundled_plugins skills
  mkdir -p -- "$skills/x" "$sb_skills/planted"
  printf '# x\n' >"$skills/x/SKILL.md"
  printf '# planted\n' >"$sb_skills/planted/SKILL.md"
  run oshbx "$d" push
  assert_success
  assert_file_contains "$sb_skills/x/SKILL.md" '# x'
  assert_not_exists "$sb_skills/planted"
  rm -rf -- "$skills" "$OSHBX_TEST_ROOT/.agents"
  mkdir -p -- "$BATS_TEST_TMPDIR/my-skills/y"
  skill_md="$BATS_TEST_TMPDIR/my-skills/y/SKILL.md"
  printf '# y\n' >"$skill_md"
  ln -s "$BATS_TEST_TMPDIR/my-skills" "$skills"
  run oshbx "$d" push
  assert_success
  assert_file_contains "$sb_skills/y/SKILL.md" '# y'
  assert_not_exists "$OSHBX_TEST_ROOT/.agents/my-skills"
}

@test "bundled-plugins: The skills of the host (No skills): oshbx warns that the sandbox runs without skills" {
  local d="$BATS_TEST_TMPDIR/proj"
  bundled_plugins skills
  run oshbx "$d" push
  assert_success
  assert_output --partial "WARNING: no skills directory at $HOME/.agents/skills; the sandbox runs without skills"
  assert_not_exists "$OSHBX_TEST_ROOT/.agents"
}

@test "bundled-plugins: The host's skills and configuration go in through their plugins (Both plugins off): a push copies no skills and no OpenSpec configuration" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  mkdir -p -- "$HOME/.agents/skills/x" "$XDG_CONFIG_HOME/openspec"
  printf '# x\n' >"$HOME/.agents/skills/x/SKILL.md"
  printf 'schema: 1\n' >"$XDG_CONFIG_HOME/openspec/config.yaml"
  run oshbx "$d" push
  assert_success
  assert_not_exists "$OSHBX_TEST_ROOT/.agents"
  assert_not_exists "$OSHBX_TEST_ROOT/.config/openspec"
}

@test "bundled-plugins: The Podman driver plugin (Podman instead of Docker): a session builds, prepares the volumes and creates the sandbox through podman" {
  local d="$BATS_TEST_TMPDIR/proj" name
  ready proj
  rm -rf -- "$OSHBX_CFG/plugins/docker"
  use_bundled plugin podman
  export MOCK_GATEWAY_DRIVER=podman
  write_plugin tools <<'PLUGIN'
oshbx_persist /sandbox/.local/share/tools data
PLUGIN
  agent_binary a 'true'
  run oshbx "$d"
  assert_success
  assert_file_contains "$MOCK_LOG" '^podman build --label oshbx.inputs='
  assert_file_contains "$MOCK_LOG" '^podman volume create '
  name="$(sb_name "$d")"
  assert_file_matches "$MOCK_LOG" "^openshell sandbox create .*--driver-config-json \\{\"podman\":\\{\"mounts\":\\[\\{\"type\":\"volume\",\"source\":\"${name}-data\","
  assert_not_called '^docker '
}

@test "bundled-plugins: The Podman driver plugin (Two driver plugins on): oshbx stops and names the two" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  use_bundled plugin podman
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'two driver plugins are on: docker and podman both call oshbx_driver'
}
