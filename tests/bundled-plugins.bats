#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

bundled_plugins() {
  ready proj
  local p
  for p; do use_bundled plugin "$p"; done
}
credential_profile() {
  configured proj
  cat >"$XDG_CONFIG_HOME/openshell/profiles/two.yaml" <<'YAML'
id: two
credentials:
  - name: api_key
    env_vars: [ZAI_CODING_PLAN_API_KEY]
    required: true
YAML
  local p
  for p; do use_bundled plugin "$p"; done
  export MOCK_PROFILES=import
}
pass_profile() { credential_profile pass; }
pass_entry() {
  local name=${2:-ZAI_CODING_PLAN_API_KEY}
  mkdir -p -- "$1/openshell"
  : >"$1/openshell/$name.gpg"
}
# The github plugin on, with the last setup and its provider in place.
github_on() {
  use_bundled plugin github
  sha256sum "$OSHBX_CFG/plugins/github/profile.yaml" >>"$OSHBX_STATE_DIR/profiles.sha256"
  touch "$OSHBX_TEST_SBOX/provider-github"
}
# Gives oshbx a PATH without the tool: a directory that has it stands in through links to its other entries.
without_tool() {
  local tool=$1 dir f view
  local -a dirs=() path=()
  IFS=: read -r -a dirs <<<"$PATH"
  for dir in "${dirs[@]}"; do
    [[ -n "$dir" ]] || continue
    if [[ -e "$dir/$tool" ]]; then
      view="$BATS_TEST_TMPDIR/without-$tool/${#path[@]}"
      mkdir -p -- "$view"
      for f in "$dir"/*; do
        [[ "${f##*/}" == "$tool" ]] || ln -s -- "$f" "$view"
      done
      dir="$view"
    fi
    path+=("$dir")
  done
  local IFS=:
  export PATH="${path[*]}"
}

@test "bundled-plugins: The profile of a provider plugin (The profile matches the binary): each plugin holds a profile.yaml for its binary, with its variable, its placement, its host and its path" {
  local row name var style header host path binary f
  for row in "${PROVIDER_PLUGINS[@]}"; do
    IFS='|' read -r name var style header host path binary <<<"$row"
    f="$ROOT/plugins/$name/profile.yaml"
    echo "plugin: $name"
    assert_file_exists "$f"
    assert_equal "$name" "$(sed -n 's/^id://p' "$f" | tr -d ' ')"
    assert_file_matches "$f" "^    env_vars: \\[$var\\]\$"
    assert_file_matches "$f" "^    auth_style: $style\$"
    assert_file_matches "$f" "^    header_name: $header\$"
    assert_equal "$host" "$(grep -E '^[[:space:]]+- host: ' "$f" | sed -E 's/^ *- host: //')"
    assert_equal "$path" "$(sed -n -E 's/^ *path: //p' "$f")"
    assert_file_matches "$f" "^binaries: \\[$binary\\]\$"
    assert_equal 1 "$(grep -v '^#' "$f" | grep -c "$var")"
    assert_file_matches "$ROOT/plugins/$name/README.md" "$var"
  done
}

@test "bundled-plugins: The profile of a provider plugin (Nothing else): each plugin holds profile.yaml and README.md alone" {
  local row name
  for row in "${PROVIDER_PLUGINS[@]}"; do
    name="${row%%|*}"
    echo "plugin: $name"
    assert_equal $'README.md\nprofile.yaml' \
      "$(find "$ROOT/plugins/$name" -mindepth 1 -maxdepth 1 | sed 's|.*/||' | LC_ALL=C sort)"
  done
}

@test "bundled-plugins: One variable a profile (Any two on together): no credential variable is in two of the profiles" {
  local row name vars=()
  for row in "${PROVIDER_PLUGINS[@]}"; do
    name="${row%%|*}"
    vars+=("$(sed -n -E 's/^ *env_vars: \[(.*)\]$/\1/p' "$ROOT/plugins/$name/profile.yaml")")
  done
  assert_equal "" "$(printf '%s\n' "${vars[@]}" | LC_ALL=C sort | uniq -d)"
}

@test "bundled-plugins: A plugin and an agent don't share a name (No bundled plugin is named as a bundled agent): no name is in agents/ and in plugins/" {
  local plugin shared=""
  for plugin in "$ROOT"/plugins/*; do
    [[ ! -e "$ROOT/agents/${plugin##*/}" ]] || shared+="${plugin##*/} "
  done
  assert_equal "" "$shared"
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
  assert_not_exists "$store/.openspec-store"
  assert_file_contains "$MOCK_LOG" "^openshell sandbox exec --no-login-shell $(sb_name "$d") -- openspec store register $target --id team --yes\$"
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

@test "bundled-plugins: The credentials in the keychain (An entry for the keychain-macos plugin): its value comes from security find-generic-password" {
  local d="$BATS_TEST_TMPDIR/proj"
  credential_profile keychain-macos
  export MOCK_SECURITY_TOKEN=t0k3n
  run oshbx "$d" setup
  assert_success
  assert_file_contains "$MOCK_LOG" '^security find-generic-password -s openshell -a ZAI_CODING_PLAN_API_KEY -w$'
  awk '/^openshell provider (create|update)/{p = 1} p && /^  ZAI_CODING_PLAN_API_KEY=t0k3n$/{ok = 1} END{exit !ok}' "$MOCK_LOG"
  run grep t0k3n "$MOCK_LOG"
  assert_output '  ZAI_CODING_PLAN_API_KEY=t0k3n'
}

@test "bundled-plugins: The credentials in the keychain (The tool is missing): the plugin returns 1, and pass gives the credential" {
  local d="$BATS_TEST_TMPDIR/proj"
  credential_profile keychain-macos pass
  pass_entry "$HOME/.password-store"
  export MOCK_PASS_TOKEN=t0k3n
  without_tool security
  run oshbx "$d" setup
  assert_success
  run grep t0k3n "$MOCK_LOG"
  assert_output '  ZAI_CODING_PLAN_API_KEY=t0k3n'
  assert_not_called '^security '
}

@test "bundled-plugins: The credentials in the keychain (A missing entry): the setup stops and names security add-generic-password" {
  local d="$BATS_TEST_TMPDIR/proj"
  credential_profile keychain-macos
  export MOCK_SECURITY_RC=44
  run oshbx "$d" setup
  assert_equal 1 "$status"
  assert_output --partial 'ERROR: missing keychain entry openshell/ZAI_CODING_PLAN_API_KEY (profile two); add it with: security add-generic-password -U -s openshell -a ZAI_CODING_PLAN_API_KEY -w'
  assert_not_called 'provider create --name two'
  assert_not_exists "$OSHBX_STATE_DIR/profiles.sha256"
}

@test "bundled-plugins: The credentials in the keychain (The keychain can't show it): the setup stops and says that the keychain can't show the entry" {
  local d="$BATS_TEST_TMPDIR/proj"
  credential_profile keychain-macos
  export MOCK_SECURITY_RC=1
  run oshbx "$d" setup
  assert_equal 1 "$status"
  assert_output --partial "ERROR: the keychain can't show openshell/ZAI_CODING_PLAN_API_KEY"
  assert_not_called 'provider create --name two'
  assert_not_exists "$OSHBX_STATE_DIR/profiles.sha256"
}

@test "bundled-plugins: The credentials in the Secret Service (An entry for the secret-service-linux plugin): its value comes from secret-tool lookup" {
  local d="$BATS_TEST_TMPDIR/proj"
  credential_profile secret-service-linux
  export MOCK_SECRET_TOOL_TOKEN=t0k3n
  run oshbx "$d" setup
  assert_success
  assert_file_contains "$MOCK_LOG" '^secret-tool lookup service openshell username ZAI_CODING_PLAN_API_KEY$'
  run grep t0k3n "$MOCK_LOG"
  assert_output '  ZAI_CODING_PLAN_API_KEY=t0k3n'
}

@test "bundled-plugins: The credentials in the Secret Service (The tool is missing): the setup stops and names the package that has secret-tool" {
  local d="$BATS_TEST_TMPDIR/proj"
  credential_profile secret-service-linux
  without_tool secret-tool
  run oshbx "$d" setup
  assert_equal 1 "$status"
  assert_output --partial 'ERROR: secret-tool is not on PATH; install it: the package libsecret-tools on Debian and Ubuntu'
  assert_not_called 'provider create --name two'
}

@test "bundled-plugins: The credentials in the Secret Service (No entry, or no Secret Service): the setup stops and names secret-tool store" {
  local d="$BATS_TEST_TMPDIR/proj"
  credential_profile secret-service-linux
  export MOCK_SECRET_TOOL_RC=1
  run oshbx "$d" setup
  assert_equal 1 "$status"
  assert_output --partial 'add it with: secret-tool store --label="openshell ZAI_CODING_PLAN_API_KEY" service openshell username ZAI_CODING_PLAN_API_KEY'
  assert_not_called 'provider create --name two'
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

@test "bundled-plugins: The GitHub layer (The check): gh --version ran in the final image, with no network, and the update notifier is off" {
  local d="$BATS_TEST_TMPDIR/proj" layer="$OSHBX_CFG/plugins/github/image"
  ready proj
  github_on
  agent_binary a 'true'
  run oshbx "$d"
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker run --rm --network none oshbx-sandbox gh --version$'
  awk '/^docker build .* -t oshbx-sandbox /{b = 1} /^docker run --rm --network none oshbx-sandbox gh --version$/{ok = b}
      END{exit !ok}' "$MOCK_LOG"
  assert_file_matches "$layer/Dockerfile" '^ENV GH_NO_UPDATE_NOTIFIER=1$'
  assert_file_matches "$layer/Dockerfile" '^COPY profile.sh /etc/profile.d/github.sh$'
  assert_file_contains "$layer/profile.sh" '^readonly GH_NO_UPDATE_NOTIFIER=1$'
}

@test "bundled-plugins: Git takes its token from gh (A push): gh auth setup-git ran in the sandbox, and git there reads the SSH spellings of GitHub as HTTPS" {
  local d="$BATS_TEST_TMPDIR/proj" exec='^openshell sandbox exec --no-login-shell \S+ -- '
  ready proj a
  github_on
  agent_binary gh true
  export GIT_CONFIG_GLOBAL="$BATS_TEST_TMPDIR/gitconfig"
  run oshbx "$d" push
  assert_success
  refute_output --partial WARNING
  assert_file_matches "$MOCK_LOG" "${exec}gh auth setup-git\$"
  assert_file_matches "$MOCK_LOG" "${exec}git config --global --replace-all url\\.https://github\\.com/\\.insteadOf git@github\\.com:\$"
  assert_file_matches "$MOCK_LOG" "${exec}git config --global --add url\\.https://github\\.com/\\.insteadOf ssh://git@github\\.com/\$"
  assert_equal $'git@github.com:\nssh://git@github.com/' "$(git config --global --get-all url.https://github.com/.insteadOf)"
}

@test "bundled-plugins: Git takes its token from gh (The plugin is off): gh didn't run in the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  agent_binary gh true
  run oshbx "$d" push
  assert_success
  run grep -e 'gh auth' -e 'git config --global' "$MOCK_LOG"
  assert_failure
}

@test "bundled-plugins: Git takes its token from gh (It fails): oshbx warns, says to run gh auth setup-git inside the sandbox, and the push goes on" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  github_on
  export GIT_CONFIG_GLOBAL="$BATS_TEST_TMPDIR/gitconfig"
  run oshbx "$d" push
  assert_success
  assert_output --partial "WARNING: could not set git up for GitHub; run 'gh auth setup-git' in the sandbox"
  assert_output --partial 'pushed: main at '
  run grep 'git config --global' "$MOCK_LOG"
  assert_failure
}

@test "bundled-plugins: The profile of GitHub comes with the plugin (The plugin is on): oshbx setup imports the profile, asks pass for GH_TOKEN and creates the provider" {
  local d="$BATS_TEST_TMPDIR/proj"
  pass_profile
  use_bundled plugin github
  pass_entry "$HOME/.password-store"
  pass_entry "$HOME/.password-store" GH_TOKEN
  export MOCK_PASS_TOKEN=t0k3n
  run oshbx "$d" setup
  assert_success
  assert_output --partial '==> profile import: github'
  assert_output --partial '==> provider create: github'
  assert_file_contains "$MOCK_LOG" '^pass show openshell/GH_TOKEN$'
  assert_file_contains "$MOCK_LOG" '^  GH_TOKEN=t0k3n$'
  run grep t0k3n <<<"$output"
  assert_failure
}

@test "bundled-plugins: The profile of GitHub comes with the plugin (The plugin is off): oshbx setup asks OpenShell nothing about github, and a sandbox gets no provider of GitHub" {
  local d="$BATS_TEST_TMPDIR/proj"
  pass_profile
  pass_entry "$HOME/.password-store"
  export MOCK_PASS_TOKEN=t0k3n
  run oshbx "$d" setup
  assert_success
  refute_output --partial github
  run grep github "$MOCK_LOG"
  assert_failure
  git -C "$d" commit -q --allow-empty -m init
  stub_agent a
  use_bundled base alpine
  use_bundled plugin docker
  agent_binary a 'true'
  forget_calls
  run oshbx "$d"
  assert_success
  assert_file_matches "$MOCK_LOG" '^openshell sandbox create '
  run grep -- '--provider github' "$MOCK_LOG"
  assert_failure
}

@test "bundled-plugins: The profile of GitHub comes with the plugin (The plugin turned off after a setup): the session says to run oshbx setup, and the sandbox made after that gets no provider of GitHub" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  github_on
  agent_binary a 'true'
  run oshbx "$d"
  assert_success
  assert_file_matches "$MOCK_LOG" '^openshell sandbox create .*--provider github'
  rm -r -- "$OSHBX_CFG/plugins/github"
  forget_calls
  run oshbx "$d"
  assert_equal 1 "$status"
  assert_output --partial "run 'oshbx setup'"
  assert_not_called 'openshell sandbox delete'
  assert_not_called 'openshell sandbox create'
  export MOCK_PROFILES=import
  forget_calls
  run oshbx "$d" setup
  assert_success
  refute_output --partial github
  run grep github "$MOCK_LOG"
  assert_failure
  forget_calls
  run oshbx "$d"
  assert_success
  assert_file_matches "$MOCK_LOG" '^openshell sandbox create '
  run grep -- '--provider github' "$MOCK_LOG"
  assert_failure
}

@test "bundled-plugins: The profile of GitHub comes with the plugin (The profile matches the binaries): the profile gives GH_TOKEN as bearer for authorization, at two hosts, to gh and git, and names no value" {
  local f="$ROOT/plugins/github/profile.yaml"
  assert_equal github "$(sed -n 's/^id://p' "$f" | tr -d ' ')"
  assert_file_matches "$f" '^    env_vars: \[GH_TOKEN\]$'
  assert_file_matches "$f" '^    auth_style: bearer$'
  assert_file_matches "$f" '^    header_name: authorization$'
  assert_equal $'api.github.com\ngithub.com' "$(grep -E '^[[:space:]]+- host: ' "$f" | sed -E 's/^ *- host: //')"
  assert_file_matches "$f" '^binaries: \[/usr/bin/gh, /usr/bin/git\]$'
  assert_equal 1 "$(grep -v '^#' "$f" | grep -c GH_TOKEN)"
}

@test "bundled-plugins: The profile of GitHub comes with the plugin (Nothing else): the plugin has its layer, profile.yaml, plugin.sh and README.md alone" {
  assert_equal $'README.md\nimage\nimage/Dockerfile\nimage/profile.sh\nplugin.sh\nprofile.yaml' \
    "$(find "$ROOT/plugins/github" -mindepth 1 | sed 's|.*/github/||' | LC_ALL=C sort)"
}
