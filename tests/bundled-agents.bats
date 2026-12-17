#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

bundled_agents() {
  ready proj
  rm -rf -- "$OSHBX_CFG/agents/a"
  local a
  for a; do use_bundled agent "$a"; done
}
through_replacement() {
  local d="$BATS_TEST_TMPDIR/proj" name v
  bundled_agents "$1"
  agent_binary "$1" 'true'
  name="$(sb_name "$d")"
  run oshbx "$d" "$1"
  assert_success
  assert_equal "$mounts_wanted" "$(mounts)"
  for v in "${@:2}"; do printf 'a session\n' >"$OSHBX_TEST_SBOX/volumes/$v"; done
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  forget_calls
  run oshbx "$d" "$1"
  assert_success
  assert_output --partial "replacing $name"
  assert_equal "$mounts_wanted" "$(mounts)"
  for v in "${@:2}"; do
    assert_not_called "docker volume create.* $v\$"
    assert_file_contains "$OSHBX_TEST_SBOX/volumes/$v" 'a session'
  done
}

@test "bundled-agents: The shape of a bundled agent (Both on): oshbx opencode starts a session of OpenCode and oshbx claude one of Claude Code" {
  local d="$BATS_TEST_TMPDIR/proj" a f
  bundled_agents opencode claude
  agent_binary opencode 'echo "a session of opencode"'
  agent_binary claude 'echo "a session of claude"'
  run oshbx "$d" opencode
  assert_success
  assert_output --partial 'a session of opencode'
  run oshbx "$d" claude
  assert_success
  assert_output --partial 'a session of claude'
  assert_file_matches "$MOCK_LOG" "^openshell sandbox exec $(sb_name "$d") --workdir /sandbox/proj -- opencode\$"
  assert_file_matches "$MOCK_LOG" "^openshell sandbox exec $(sb_name "$d") --workdir /sandbox/proj -- claude\$"
  for a in opencode claude; do
    for f in plugin.sh image/Dockerfile network.yaml README.md; do
      assert_file_exists "$ROOT/agents/$a/$f"
    done
    assert_file_matches "$ROOT/agents/$a/plugin.sh" "^oshbx_agent $a\$"
  done
}

@test "bundled-agents: The OpenCode layer (The binary runs): the layer checks opencode --version as it builds" {
  assert_file_matches "$ROOT/agents/opencode/image/Dockerfile" '^RUN .*opencode --version'
}

@test "bundled-agents: The OpenCode layer (Root-owned configuration): /etc/opencode is written by the build, for root, and the image ends as the user of the sandbox" {
  local f="$ROOT/agents/opencode/image/Dockerfile"
  assert_file_matches "$f" '^COPY opencode.jsonc sandbox.AGENTS.md /etc/opencode/$'
  run grep -- '--chown' "$f"
  assert_failure
  run tail -n 1 "$f"
  assert_output 'USER 1000'
}

@test "bundled-agents: The sandbox configuration of OpenCode (No provider baked in): the file holds no provider block and no MCP server, and each is there as a comment" {
  local f="$ROOT/agents/opencode/image/opencode.jsonc" json
  json="$(grep -v '^ *//' "$f")"
  run jq -e 'has("provider") or has("mcp") | not' <<<"$json"
  assert_success
  run jq -r '.instructions[]' <<<"$json"
  assert_output '/etc/opencode/sandbox.AGENTS.md'
  run jq -e '(.permissions | length > 0) and (.policies | length > 0)' <<<"$json"
  assert_success
  assert_file_contains "$f" '// "provider": {'
  assert_file_contains "$f" '// "mcp": {'
}

@test "bundled-agents: The sandbox configuration of OpenCode (No update from inside): the file turns off the self-updater of OpenCode" {
  local f="$ROOT/agents/opencode/image/opencode.jsonc" json
  json="$(grep -v '^ *//' "$f")"
  run jq -r '.update' <<<"$json"
  assert_output 'disable'
}

@test "bundled-agents: The endpoints of OpenCode (In the assembled policy): the assembled policy holds its entries under keys that start with opencode_, and no endpoint of a plugin" {
  local d="$BATS_TEST_TMPDIR/proj" net="$ROOT/agents/opencode/network.yaml"
  bundled_agents opencode
  use_bundled plugin mise
  agent_binary opencode 'true'
  run oshbx "$d" opencode
  assert_success
  run grep -o -E '^  opencode_[a-z_]+:' "$(assembled_policy)"
  assert_output "$(printf '  opencode_models:\n  opencode_installs:')"
  assert_equal "$(printf 'models.opencode.ai\nregistry.npmjs.org\ngithub.com')" "$(grep -E '^[[:space:]]+- host: ' "$net" | sed -E 's/^ *- host: //')"
}

@test "bundled-agents: OpenCode persists its sessions (A replacement sandbox): the sessions, the history, and the plans of OpenCode are still there" {
  local name
  name="$(sb_name "$BATS_TEST_TMPDIR/proj")"
  mounts_wanted="$(mount_entry "$name-data" /sandbox/.local/share/opencode)
$(mount_entry "$name-state" /sandbox/.local/state/opencode)
$(mount_entry "$name-plan" /sandbox/.opencode/plan)
$(checkout_mount "$BATS_TEST_TMPDIR/proj")"
  through_replacement opencode "$name-data" "$name-state" "$name-plan"
}

@test "bundled-agents: What OpenCode removes (Planted before the push): a configuration file in its HOME and one under .config are gone when the agent starts" {
  local d="$BATS_TEST_TMPDIR/proj" home="$OSHBX_TEST_ROOT"
  bundled_agents opencode
  agent_binary opencode 'echo planted >"$OSHBX_TEST_ROOT/opencode.jsonc"; mkdir -p "$OSHBX_TEST_ROOT/.config/opencode" "$OSHBX_TEST_ROOT/.opencode"; echo planted >"$OSHBX_TEST_ROOT/.config/opencode/plugin.json"; echo planted >"$OSHBX_TEST_ROOT/.opencode/plugin.json"'
  run oshbx "$d" opencode
  assert_success
  assert_file_contains "$home/opencode.jsonc" planted
  assert_file_contains "$home/.config/opencode/plugin.json" planted
  assert_file_contains "$home/.opencode/plugin.json" planted
  agent_binary opencode '[[ ! -e "$OSHBX_TEST_ROOT/opencode.jsonc" && ! -e "$OSHBX_TEST_ROOT/.config/opencode" && ! -e "$OSHBX_TEST_ROOT/.opencode/plugin.json" ]]'
  run oshbx "$d" opencode
  assert_success
  assert_not_exists "$home/opencode.jsonc"
  assert_not_exists "$home/.config/opencode"
  assert_not_exists "$home/.opencode/plugin.json"
}

@test "bundled-agents: What OpenCode removes (The plans stay): a plan under .opencode/plan is still there when the agent starts" {
  local d="$BATS_TEST_TMPDIR/proj" home="$OSHBX_TEST_ROOT"
  bundled_agents opencode
  agent_binary opencode 'true'
  run oshbx "$d" opencode
  assert_success
  mkdir -p -- "$home/.opencode/plan"
  printf 'a plan\n' >"$home/.opencode/plan/a plan.md"
  printf 'planted\n' >"$home/.opencode/plugin.json"
  run oshbx "$d" opencode
  assert_success
  assert_file_contains "$home/.opencode/plan/a plan.md" 'a plan'
  assert_not_exists "$home/.opencode/plugin.json"
}

@test "bundled-agents: What OpenCode removes (Read-only .opencode): a non-writable .opencode directory is skipped" {
  local d="$BATS_TEST_TMPDIR/proj" home="$OSHBX_TEST_ROOT"
  bundled_agents opencode
  agent_binary opencode 'true'
  run oshbx "$d" opencode
  assert_success
  mkdir -p -- "$home/.opencode/plan"
  chmod 555 "$home/.opencode"
  run oshbx "$d" opencode
  chmod 755 "$home/.opencode"
  assert_success
  assert_dir_exists "$home/.opencode/plan"
}

@test "bundled-agents: What OpenCode copies in (The host's configuration): AGENTS.md and opencode.jsonc are in the sandbox after the push, a link is followed, and the rest of the directory stays out" {
  local d="$BATS_TEST_TMPDIR/proj" cfg="$XDG_CONFIG_HOME/opencode" sb_cfg="$OSHBX_TEST_ROOT/.config/opencode"
  bundled_agents opencode
  mkdir -p -- "$cfg" "$BATS_TEST_TMPDIR/my-agents/rev"
  printf 'rules\n' >"$cfg/AGENTS.md"
  printf '{}\n' >"$cfg/opencode.jsonc"
  printf '{"token": "a secret of the host"}\n' >"$cfg/auth.json"
  readme="$BATS_TEST_TMPDIR/my-agents/rev/README.md"
  printf '# rev\n' >"$readme"
  ln -s "$BATS_TEST_TMPDIR/my-agents" "$cfg/agents"
  run oshbx "$d" push
  assert_success
  assert_file_contains "$sb_cfg/AGENTS.md" rules
  assert_file_exists "$sb_cfg/opencode.jsonc"
  assert_file_contains "$sb_cfg/agents/rev/README.md" '# rev'
  assert_not_exists "$sb_cfg/agents/my-agents"
  assert_not_exists "$sb_cfg/auth.json"
}

@test "bundled-agents: OpenCode checks its image (The check): opencode --version ran in the final image, with no network" {
  local d="$BATS_TEST_TMPDIR/proj"
  bundled_agents opencode
  agent_binary opencode 'true'
  run oshbx "$d" opencode
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker run --rm --network none oshbx-sandbox opencode --version$'
  awk '/^docker build .* -t oshbx-sandbox /{b = 1} /^docker run --rm --network none oshbx-sandbox opencode --version$/{ok = b}
      END{exit !ok}' "$MOCK_LOG"
}

@test "bundled-agents: The Claude Code agent (The binary runs): the layer checks claude --version as it builds" {
  assert_file_matches "$ROOT/agents/claude/image/Dockerfile" 'if "\$bin" --version'
  assert_file_matches "$ROOT/agents/claude/image/Dockerfile" 'exec install -m 755 "\$bin" /usr/local/bin/claude'
}

@test "bundled-agents: The Claude Code agent (The host's configuration): it is in the sandbox after a push, under the directory that persists, and the rest of the host's stays out" {
  local d="$BATS_TEST_TMPDIR/proj" cfg="$HOME/.claude" sb_cfg="$OSHBX_TEST_ROOT/.local/share/claude"
  bundled_agents claude
  mkdir -p -- "$cfg/rules"
  printf 'rules\n' >"$cfg/CLAUDE.md"
  printf '{"model": "sonnet"}\n' >"$cfg/settings.json"
  printf 'a prompt of the host\n' >"$cfg/history.jsonl"
  printf '# rev\n' >"$cfg/rules/rev.md"
  run oshbx "$d" push
  assert_success
  assert_file_contains "$sb_cfg/CLAUDE.md" rules
  assert_file_contains "$sb_cfg/settings.json" sonnet
  assert_file_contains "$sb_cfg/rules/rev.md" '# rev'
  assert_not_exists "$sb_cfg/history.jsonl"
}

@test "bundled-agents: Claude Code follows its documentation (Its state persists): the sessions of Claude Code are still there after a replacement" {
  local name
  name="$(sb_name "$BATS_TEST_TMPDIR/proj")"
  run grep '^ENV CLAUDE_CONFIG_DIR=/sandbox/.local/share/claude$' "$ROOT/agents/claude/image/Dockerfile"
  assert_success
  mounts_wanted="$(mount_entry "$name-claude" /sandbox/.local/share/claude)
$(checkout_mount "$BATS_TEST_TMPDIR/proj")"
  through_replacement claude "$name-claude"
}

@test "bundled-agents: The example profile of the Claude Code agent (The example matches the binary): the example declares ANTHROPIC_API_KEY as auth_style: header for the x-api-key header, for api.anthropic.com and /usr/local/bin/claude" {
  local f="$ROOT/examples/profiles/anthropic.yaml"
  assert_file_exists "$f"
  assert_file_matches "$f" '^    env_vars: \[ANTHROPIC_API_KEY\]$'
  assert_file_matches "$f" '^    auth_style: header$'
  assert_file_matches "$f" '^    header_name: x-api-key$'
  assert_equal 'api.anthropic.com' "$(grep -E '^[[:space:]]+- host: ' "$f" | sed -E 's/^ *- host: //')"
  assert_file_matches "$f" '^binaries: \[/usr/local/bin/claude\]$'
}

@test "bundled-agents: The README of the Claude Code agent (The names are there): the README names the example, the entry of pass and the header" {
  local f="$ROOT/agents/claude/README.md"
  assert_file_contains "$f" 'examples/profiles/anthropic.yaml'
  assert_file_contains "$f" 'openshell/ANTHROPIC_API_KEY'
  assert_file_contains "$f" 'x-api-key'
}

@test "bundled-agents: Both agents run on the base (Alpine): the chain is built on alpine with both agents on, and both checks run on the result" {
  local d="$BATS_TEST_TMPDIR/proj"
  bundled_agents opencode claude
  use_bundled base alpine
  : >"$OSHBX_CFG/bases/alpine/alpine-marker"
  agent_binary opencode 'true'
  agent_binary claude 'true'
  run oshbx "$d" opencode
  assert_success
  awk '/^docker build context: alpine-marker$/{b = 1; next}
      /^docker build context: (managed-settings.json|opencode.jsonc)$/{ok = ok || b} END{exit !ok}' "$MOCK_LOG"
  assert_file_contains "$MOCK_LOG" '^docker run --rm --network none oshbx-sandbox opencode --version$'
  assert_file_contains "$MOCK_LOG" '^docker run --rm --network none oshbx-sandbox claude --version$'
  run oshbx "$d" claude
  assert_success
}
