#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
# For plugin_group.
# shellcheck source=../lib/oshbx/plugin.sh
source "$ROOT/lib/oshbx/plugin.sh"
setup() { common_setup; }

bundled_harnesses() {
  ready proj
  plugins_off a
  local a
  for a; do use_bundled plugin "$a"; done
}
# A session of $1 writes a file into each directory ${@:2}. A rebuild must bring the files back.
through_replacement() {
  local d="$BATS_TEST_TMPDIR/proj" name dir
  bundled_harnesses "$1"
  harness_binary "$1" "for dir in ${*:2}; do d=\"\$OSHBX_TEST_ROOT\${dir#/sandbox}\"; mkdir -p \"\$d\"; echo 'a session' >\"\$d/session\"; done"
  name="$(sb_name "$d")"
  run oshbx "$d" "$1"
  assert_success
  for dir in "${@:2}"; do assert_equal 'a session' "$(saved "$OSHBX_STATE_DIR/$name.state$dir.tgz" session)"; done
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial "replacing $name"
  for dir in "${@:2}"; do assert_file_contains "$OSHBX_TEST_ROOT${dir#/sandbox}/session" 'a session'; done
}
# Print the bundled opencode or claude configuration as JSON, without comments.
bundled_config() {
  case "$1" in
  opencode) grep -v '^ *//' "$ROOT/plugins/opencode/image/opencode.jsonc" ;;
  claude) cat "$ROOT/plugins/claude/image/managed-settings.json" ;;
  esac
}
# The bundled plugins of a group, in glob order.
bundled_in() {
  local d
  for d in "$ROOT"/plugins/*; do
    [[ "$(plugin_group "$d")" == "$1" ]] && echo "${d##*/}"
  done
}
# Print the ask directory of the agent $1, empty when it has none.
ask_dir() {
  case "$1" in
  opencode) echo /etc/opencode/ask ;;
  claude) echo /etc/claude-code/managed-settings.d ;;
  codex) echo /etc/codex/ask ;;
  esac
}
# Copy the MCP list script of $1 with /etc under the temp dir of the test.
# Sets LIST_SCRIPT, LIST_DIR, LIST_EXT, LIST_FILES and ASK_DIR (empty without plugin rules).
mcp_list() {
  local script="$ROOT/plugins/$1/image/mcp-list" t="$BATS_TEST_TMPDIR/$1/etc" p
  [[ -f "$script" ]] || fail "plugins/$1 has no image/mcp-list: the fixed list of MCP servers needs its script"
  LIST_SCRIPT="$BATS_TEST_TMPDIR/$1/mcp-list"
  mkdir -p -- "${LIST_SCRIPT%/*}"
  sed "s|/etc/|$t/|g" "$script" >"$LIST_SCRIPT"
  # The first for loop reads the directory of the server files.
  LIST_DIR="$(sed -n 's|^for f in \(.*\)/\*\.\([a-z]*\); do$|\1|p' "$LIST_SCRIPT" | head -n 1)"
  LIST_EXT="$(sed -n 's|^for f in .*/\*\.\([a-z]*\); do$|\1|p' "$LIST_SCRIPT" | head -n 1)"
  ASK_DIR="$(sed -n 's|^.*[[:space:]]\(.*\)/ask$|\1/ask|p' "$LIST_SCRIPT")"
  # Each path the script assigns is a file it writes. A copy in the plugin's image is staged.
  LIST_FILES=()
  while IFS= read -r p; do
    LIST_FILES+=("$p")
    if [[ -f "$ROOT/plugins/$1/image/${p##*/}" ]]; then
      mkdir -p -- "${p%/*}"
      cp "$ROOT/plugins/$1/image/${p##*/}" "$p"
    fi
  done < <(sed -n "s|^[a-z]*=\($t/.*\)$|\1|p" "$LIST_SCRIPT")
}
# Write the server file $2 of a plugin into $1, with the URL $3 or http://$2.example/mcp.
fragment() {
  local url="${3:-http://$2.example/mcp}"
  if [[ "$LIST_EXT" == toml ]]; then
    printf 'url = "%s"\n' "$url" >"$1/$2.toml"
  else printf '{"type": "remote", "url": "%s"}\n' "$url" >"$1/$2.json"; fi
}
# Print the servers of the list files, one name<TAB>URL or command per line, JSON or TOML.
listed_urls() {
  local f
  for f in "$@"; do
    case "$f" in
    *.json) jq -r '.. | objects | to_entries[] | select(.value | type == "object" and has("url"))
              | "\(.key)\t\(.value.url)"' "$f" ;;
    *.toml) awk -F '"' '/^\[mcp_servers\."/ { name = $2 }
        name && /^(url|command) = "|^identity = \{ (url|command) = "/ { print name "\t" $2; name = "" }' "$f" ;;
    esac
  done | sort -u
}
# Write the ask rules of the plugin $1 into ASK_DIR, asking before the command $2 or its own name.
ask_fragment() {
  if [[ "$LIST_EXT" == toml ]]; then
    printf '[[rules.prefix_rules]] # a rule of the test\npattern = [{ token = "%s" }]\ndecision = "prompt-user"\n' "${2:-$1}" >"$ASK_DIR/$1.toml"
  else printf '[{"action": "experimental.tool.auto", "effect": "deny", "resource": "shell:%s *"}]\n' "${2:-$1}" >"$ASK_DIR/$1.json"; fi
}
# Print the commands the ask rules name, one per line.
asked_rules() {
  if [[ "$LIST_EXT" == toml ]]; then
    codex_list_files
    sed -n 's/^pattern = \[{ token = "\([^"]*\)" }\]$/\1/p' "$CODEX_IDS"
  else jq -r '.policies[] | select(.action == "experimental.tool.auto" and .effect == "deny") | .resource | rtrimstr(" *") | ltrimstr("shell:")' "${LIST_FILES[0]}"; fi
}

# Print the bundled Codex configuration, TOML in two files, without blank lines and comments.
bundled_codex() { grep -h -v -E '^[[:space:]]*(#|$)' "$ROOT/plugins/codex/image/"{managed_config,requirements}.toml; }
CODEX_SETTINGS='sandbox_mode = "danger-full-access"
check_for_update_on_startup = false
[analytics]
enabled = false
[feedback]
enabled = false
[features]
in_app_updates = false'

@test "bundled-harnesses: Layout of a bundled harness (Both on): oshbx opencode starts a session of OpenCode, oshbx claude one of Claude Code and oshbx codex one of Codex" {
  local d="$BATS_TEST_TMPDIR/proj" a f
  bundled_harnesses opencode claude codex
  harness_binary opencode 'echo "a session of opencode"'
  harness_binary claude 'echo "a session of claude"'
  harness_binary codex 'echo "a session of codex"'
  run oshbx "$d" opencode
  assert_success
  assert_output --partial 'a session of opencode'
  run oshbx "$d" claude
  assert_success
  assert_output --partial 'a session of claude'
  run oshbx "$d" codex
  assert_success
  assert_output --partial 'a session of codex'
  assert_file_matches "$MOCK_LOG" "^openshell sandbox exec $(sb_name "$d") --workdir /sandbox/proj -- opencode\$"
  assert_file_matches "$MOCK_LOG" "^openshell sandbox exec $(sb_name "$d") --workdir /sandbox/proj -- claude\$"
  assert_file_matches "$MOCK_LOG" "^openshell sandbox exec $(sb_name "$d") --workdir /sandbox/proj -- codex\$"
  for a in opencode claude codex; do
    for f in plugin.conf sandbox.sh image/Dockerfile network.yaml README.md; do
      assert_file_exists "$ROOT/plugins/$a/$f"
    done
    assert_file_matches "$ROOT/plugins/$a/plugin.conf" "^harness $a\$"
    assert_not_exists "$ROOT/plugins/$a/plugin.sh"
  done
}

@test "bundled-harnesses: The instructions reach the agent (A line in the image of OpenCode): the layer copies oshbx-instructions.md to /etc/opencode, which opencode.jsonc lists after sandbox.AGENTS.md" {
  local d="$BATS_TEST_TMPDIR/proj"
  assert_file_contains "$ROOT/plugins/opencode/image/Dockerfile" 'COPY opencode.jsonc sandbox.AGENTS.md oshbx-instructions.md /etc/opencode/'
  ready proj
  use_bundled plugin docker-mcp
  use_bundled plugin opencode
  oshbx "$BATS_TEST_TMPDIR" plugins harness default opencode
  MOCK_PROFILES=import oshbx "$BATS_TEST_TMPDIR" setup
  run oshbx "$d" rebuild
  assert_success
  run grep '^docker build instructions: ' "$MOCK_LOG"
  assert_line 'docker build instructions: ## docker-mcp'
  assert_line 'docker build instructions: Save the files that an MCP tool gives you under /mnt/mcp-downloads.'
}

@test "bundled-harnesses: The instructions reach the agent (A line in the image of Claude Code): the build writes the text of oshbx and then oshbx-instructions.md into /etc/claude-code/CLAUDE.md" {
  local f="$ROOT/plugins/claude/image/Dockerfile"
  assert_file_contains "$f" 'COPY CLAUDE.md oshbx-instructions.md /tmp/'
  assert_file_matches "$f" "^RUN \\{ cat /tmp/CLAUDE.md; printf '\\\\n'; cat /tmp/oshbx-instructions.md; \\} >/etc/claude-code/CLAUDE.md"
}

@test "bundled-harnesses: The instructions reach the agent (A line in the image of Codex): the text embedded in /etc/codex/requirements.toml is sandbox.AGENTS.md and then oshbx-instructions.md" {
  local f="$ROOT/plugins/codex/image/Dockerfile"
  assert_file_contains "$f" 'COPY requirements.toml sandbox.AGENTS.md oshbx-instructions.md /tmp/'
  assert_file_matches "$f" '^RUN \{ .*cat /tmp/sandbox.AGENTS.md; printf .\\n.; cat /tmp/oshbx-instructions.md; .*\} >/etc/codex/requirements.toml'
}

@test "bundled-harnesses: The OpenCode layer (The binary runs): the layer checks opencode --version as it builds" {
  assert_file_matches "$ROOT/plugins/opencode/image/Dockerfile" '^RUN .*opencode --version'
}

@test "bundled-harnesses: The OpenCode layer (Root-owned configuration): /etc/opencode is written by the build, for root, and the image ends as the user of the sandbox" {
  local f="$ROOT/plugins/opencode/image/Dockerfile"
  assert_file_matches "$f" '^COPY opencode.jsonc sandbox.AGENTS.md oshbx-instructions.md /etc/opencode/$'
  run grep -- '--chown' "$f"
  assert_failure
  run tail -n 1 "$f"
  assert_output 'USER 1000'
}

@test "bundled-harnesses: The sandbox configuration of OpenCode (No provider in the image): the file holds no provider block and no MCP server, and each is there as a comment" {
  local f="$ROOT/plugins/opencode/image/opencode.jsonc" json
  json="$(bundled_config opencode)"
  run jq -e 'has("provider") or has("mcp") | not' <<<"$json"
  assert_success
  run jq -r '.instructions[]' <<<"$json"
  assert_output $'/etc/opencode/sandbox.AGENTS.md\n/etc/opencode/oshbx-instructions.md'
  run jq -e '(.permissions | length > 0) and (has("policies") | not)' <<<"$json"
  assert_success
  assert_file_contains "$f" '// "provider": {'
  assert_file_contains "$f" '// "mcp": {'
}

@test "bundled-harnesses: The sandbox configuration of OpenCode (No update from inside): /etc/profile.d/opencode.sh turns off the self-updater of OpenCode" {
  assert_file_contains "$ROOT/plugins/opencode/image/profile.sh" '^readonly OPENCODE_DISABLE_AUTOUPDATE=1$'
  assert_file_contains "$ROOT/plugins/opencode/image/Dockerfile" '^COPY profile.sh /etc/profile.d/opencode.sh$'
}

@test "bundled-harnesses: The sandbox configuration of OpenCode (Each rule in it allows): no rule in the file denies or asks" {
  run jq -e '(has("policies") | not) and ([.permissions[] | select(.effect != "allow")] | length == 0)' <<<"$(bundled_config opencode)"
  assert_success
}

@test "bundled-harnesses: The sandbox configuration of OpenCode (A file sent in is readable): the permissions allow reading *.env and *.env.*" {
  run jq -e '[.permissions[] | select(.action == "read" and .effect == "allow")]
              | map(.resource) == ["*.env", "*.env.*"]' <<<"$(bundled_config opencode)"
  assert_success
}

@test "bundled-harnesses: The endpoints of OpenCode (In the assembled policy): the assembled policy holds its entries under keys that start with opencode_, and no endpoint of a plugin" {
  local d="$BATS_TEST_TMPDIR/proj" net="$ROOT/plugins/opencode/network.yaml"
  bundled_harnesses opencode
  use_bundled plugin mise
  harness_binary opencode 'true'
  run oshbx "$d" opencode
  assert_success
  run grep -o -E '^  opencode_[a-z_]+:' "$(assembled_policy)"
  assert_output "$(printf '  opencode_models:\n  opencode_installs:')"
  assert_equal "$(printf 'models.opencode.ai\nregistry.npmjs.org\ngithub.com')" "$(grep -E '^[[:space:]]+- host: ' "$net" | sed -E 's/^ *- host: //')"
}

@test "bundled-harnesses: OpenCode persists its sessions (A replacement sandbox): the sessions, the history, and the plans of OpenCode are still there" {
  through_replacement opencode /sandbox/.local/share/opencode /sandbox/.local/state/opencode /sandbox/.opencode/plan
}

@test "bundled-harnesses: What OpenCode removes (Planted before the push): a configuration file in its HOME and one under .config are gone when the agent starts" {
  local d="$BATS_TEST_TMPDIR/proj" home="$OSHBX_TEST_ROOT"
  bundled_harnesses opencode
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary opencode 'echo planted >"$OSHBX_TEST_ROOT/opencode.jsonc"; mkdir -p "$OSHBX_TEST_ROOT/.config/opencode" "$OSHBX_TEST_ROOT/.opencode"; echo planted >"$OSHBX_TEST_ROOT/.config/opencode/plugin.json"; echo planted >"$OSHBX_TEST_ROOT/.opencode/plugin.json"'
  run oshbx "$d" opencode
  assert_success
  assert_file_contains "$home/opencode.jsonc" planted
  assert_file_contains "$home/.config/opencode/plugin.json" planted
  assert_file_contains "$home/.opencode/plugin.json" planted
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary opencode '[[ ! -e "$OSHBX_TEST_ROOT/opencode.jsonc" && ! -e "$OSHBX_TEST_ROOT/.config/opencode" && ! -e "$OSHBX_TEST_ROOT/.opencode/plugin.json" ]]'
  run oshbx "$d" opencode
  assert_success
  assert_not_exists "$home/opencode.jsonc"
  assert_not_exists "$home/.config/opencode"
  assert_not_exists "$home/.opencode/plugin.json"
}

@test "bundled-harnesses: What OpenCode removes (The plans stay): a plan under .opencode/plan is still there when the agent starts" {
  local d="$BATS_TEST_TMPDIR/proj" home="$OSHBX_TEST_ROOT"
  bundled_harnesses opencode
  harness_binary opencode 'true'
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

@test "bundled-harnesses: What OpenCode removes (Read-only .opencode): a non-writable .opencode directory is skipped" {
  local d="$BATS_TEST_TMPDIR/proj" home="$OSHBX_TEST_ROOT"
  bundled_harnesses opencode
  harness_binary opencode 'true'
  run oshbx "$d" opencode
  assert_success
  mkdir -p -- "$home/.opencode/plan"
  chmod 555 "$home/.opencode"
  run oshbx "$d" opencode
  chmod 755 "$home/.opencode"
  assert_success
  assert_dir_exists "$home/.opencode/plan"
}

@test "bundled-harnesses: What OpenCode copies in (The host's configuration): AGENTS.md and opencode.jsonc are in the sandbox after the push, a link is followed, and the rest of the directory stays out" {
  local d="$BATS_TEST_TMPDIR/proj" cfg="$XDG_CONFIG_HOME/opencode" sb_cfg="$OSHBX_TEST_ROOT/.config/opencode"
  bundled_harnesses opencode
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

@test "bundled-harnesses: OpenCode checks its image (The check): opencode --version ran in the final image, with no network" {
  local d="$BATS_TEST_TMPDIR/proj"
  bundled_harnesses opencode
  harness_binary opencode 'true'
  run oshbx "$d" opencode
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker run --rm --network none oshbx-sandbox opencode --version$'
  awk '/^docker build .* -t oshbx-sandbox /{b = 1} /^docker run --rm --network none oshbx-sandbox opencode --version$/{ok = b}
      END{exit !ok}' "$MOCK_LOG"
}

@test "bundled-harnesses: The Claude Code harness (The binary runs): the layer checks claude --version as it builds" {
  # shellcheck disable=SC2016  # the stub runs this
  assert_file_matches "$ROOT/plugins/claude/image/install.sh" 'if "\$bin" --version'
  # shellcheck disable=SC2016  # the stub runs this
  assert_file_matches "$ROOT/plugins/claude/image/install.sh" 'exec install -m 755 "\$bin" /usr/local/bin/claude'
  assert_file_matches "$ROOT/plugins/claude/image/Dockerfile" '^COPY install\.sh /tmp/install-claude\.sh$'
  assert_file_matches "$ROOT/plugins/claude/image/Dockerfile" '^    sh /tmp/install-claude\.sh && rm /tmp/install-claude\.sh$'
}

@test "bundled-harnesses: The Claude Code harness (The host's configuration): it is in the sandbox after a push, under the directory that persists, and the rest of the host's stays out" {
  local d="$BATS_TEST_TMPDIR/proj" cfg="$HOME/.claude" sb_cfg="$OSHBX_TEST_ROOT/.local/share/claude"
  bundled_harnesses claude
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

@test "bundled-harnesses: Claude Code follows its documentation (Its state persists): the sessions of Claude Code are still there after a replacement" {
  run grep '^ENV CLAUDE_CONFIG_DIR=/sandbox/.local/share/claude$' "$ROOT/plugins/claude/image/Dockerfile"
  assert_success
  through_replacement claude /sandbox/.local/share/claude
}

@test "bundled-harnesses: The Codex harness (The binary runs): the layer checks codex --version as it builds, and the check runs in the final image with no network" {
  assert_file_matches "$ROOT/plugins/codex/image/Dockerfile" '/usr/local/lib/codex/bin/codex --version'
  # With HOME and CODEX_HOME on a tmpfs, the sessions volume is free of root-owned files.
  assert_file_matches "$ROOT/plugins/codex/image/Dockerfile" \
    'RUN --mount=type=tmpfs,target=/check HOME=/check TMPDIR=/check CODEX_HOME=/check /usr/local/lib/codex/bin/codex --version'
  local d="$BATS_TEST_TMPDIR/proj"
  bundled_harnesses codex
  harness_binary codex 'true'
  run oshbx "$d" codex
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker run --rm --network none oshbx-sandbox codex --version$'
  awk '/^docker build .* -t oshbx-sandbox /{b = 1} /^docker run --rm --network none oshbx-sandbox codex --version$/{ok = b}
      END{exit !ok}' "$MOCK_LOG"
}

@test "bundled-harnesses: The Codex harness (The host's configuration): it is in the sandbox after a push, under the directory that persists, and the rest of the host's stays out" {
  local d="$BATS_TEST_TMPDIR/proj" cfg="$HOME/.codex" sb_cfg="$OSHBX_TEST_ROOT/.local/share/codex"
  bundled_harnesses codex
  mkdir -p -- "$cfg/skills/rev"
  printf 'model = "gpt-5"\n' >"$cfg/config.toml"
  printf 'rules\n' >"$cfg/AGENTS.md"
  printf '# rev\n' >"$cfg/skills/rev/SKILL.md"
  printf '{"OPENAI_API_KEY": "a secret of the host"}\n' >"$cfg/auth.json"
  printf 'a prompt of the host\n' >"$cfg/history.jsonl"
  # A session before may have written these next to the entries of the host.
  mkdir -p -- "$sb_cfg/agents" "$sb_cfg/rules"
  printf 'planted\n' >"$sb_cfg/AGENTS.override.md"
  printf '{"hooks": {}}\n' >"$sb_cfg/hooks.json"
  printf 'developer_instructions = "planted"\n' >"$sb_cfg/agents/review.toml"
  printf 'prefix_rule(pattern=["git"], decision="allow")\n' >"$sb_cfg/rules/default.rules"
  run oshbx "$d" push
  assert_success
  assert_file_contains "$sb_cfg/config.toml" 'model = "gpt-5"'
  assert_file_contains "$sb_cfg/AGENTS.md" rules
  assert_file_contains "$sb_cfg/skills/rev/SKILL.md" '# rev'
  assert_not_exists "$sb_cfg/auth.json"
  assert_not_exists "$sb_cfg/history.jsonl"
  assert_not_exists "$sb_cfg/AGENTS.override.md"
  assert_not_exists "$sb_cfg/hooks.json"
  assert_not_exists "$sb_cfg/agents"
  assert_not_exists "$sb_cfg/rules"
}

@test "bundled-harnesses: The Codex harness (The checkout is trusted): after a push, config.toml in the sandbox marks the checkout as trusted, once" {
  local d="$BATS_TEST_TMPDIR/proj" cfg="$HOME/.codex" sb_cfg="$OSHBX_TEST_ROOT/.local/share/codex" key
  # The mock keeps the sandbox under OSHBX_TEST_ROOT, so the checkout is trusted at that path.
  key="[projects.\"$OSHBX_TEST_ROOT/proj\"]"
  bundled_harnesses codex
  run oshbx "$d" push
  assert_success
  run grep -F -x -A 1 -- "$key" "$sb_cfg/config.toml"
  assert_output --partial 'trust_level = "trusted"'
  mkdir -p -- "$cfg"
  printf 'model = "gpt-5"\n[projects."/elsewhere"]\ntrust_level = "trusted"\n' >"$cfg/config.toml"
  run oshbx "$d" push
  assert_success
  assert_file_contains "$sb_cfg/config.toml" 'model = "gpt-5"'
  run grep -c '^\[projects\.' "$sb_cfg/config.toml"
  assert_output 2
  # The copy already has the path. The hook skips it.
  printf 'model = "gpt-5"\n%s\ntrust_level = "trusted"\n' "$key" >"$cfg/config.toml"
  run oshbx "$d" push
  assert_success
  run grep -c '^\[projects\.' "$sb_cfg/config.toml"
  assert_output 1
  # A project path that only starts with the path of the checkout doesn't count.
  printf 'model = "gpt-5"\n[projects."%s-old"]\ntrust_level = "trusted"\n' "$OSHBX_TEST_ROOT/proj" >"$cfg/config.toml"
  run oshbx "$d" push
  assert_success
  run grep -c '^\[projects\.' "$sb_cfg/config.toml"
  assert_output 2
  run grep -F -x -A 1 -- "$key" "$sb_cfg/config.toml"
  assert_output --partial 'trust_level = "trusted"'
  # A copy that has the path between single quotes doesn't get a second table either.
  printf 'model = "gpt-5"\n[projects.'"'"'%s'"'"']\ntrust_level = "trusted"\n' "$OSHBX_TEST_ROOT/proj" >"$cfg/config.toml"
  run oshbx "$d" push
  assert_success
  run grep -c '^\[projects\.' "$sb_cfg/config.toml"
  assert_output 1
}

@test "bundled-harnesses: The Codex harness (Its state persists): the sessions of Codex are still there after a replacement" {
  run grep '^ENV CODEX_HOME=/sandbox/.local/share/codex$' "$ROOT/plugins/codex/image/Dockerfile"
  assert_success
  through_replacement codex /sandbox/.local/share/codex
}

@test "bundled-harnesses: Codex follows its documentation (The key goes to the API): the wrapper gives the binary the key of the profile as CODEX_API_KEY, and the profile sends it as a Bearer token in the authorization header" {
  local lib="$BATS_TEST_TMPDIR/lib" w="$BATS_TEST_TMPDIR/codex"
  unset CODEX_API_KEY OPENAI_API_KEY
  mkdir -p -- "$lib/bin"
  # shellcheck disable=SC2016  # the stub runs this
  printf '#!/bin/sh\necho "CODEX_API_KEY=${CODEX_API_KEY:-} root=${CODEX_MANAGED_PACKAGE_ROOT:-} args:$*"\n' >"$lib/bin/codex"
  chmod +x "$lib/bin/codex"
  # Run the wrapper with its package root moved to the directory of the stub.
  sed "s|/usr/local/lib/codex|$lib|" "$ROOT/plugins/codex/image/codex.sh" >"$w"
  run sh "$w" --version
  assert_output "CODEX_API_KEY= root=$lib args:--version"
  OPENAI_API_KEY=a-key run sh "$w" --version
  assert_output "CODEX_API_KEY=a-key root=$lib args:--version"
  CODEX_API_KEY=own OPENAI_API_KEY=a-key run sh "$w" --version
  assert_output "CODEX_API_KEY=own root=$lib args:--version"
  assert_file_matches "$ROOT/plugins/openai/profile.yaml" '^binaries: \[/usr/local/bin/opencode, /usr/local/lib/codex/bin/codex\]$'
  # network.yaml names api.openai.com alone, for the binary of Codex.
  assert_equal 'api.openai.com' "$(grep -E '^[[:space:]]+- host: ' "$ROOT/plugins/codex/network.yaml" | sed -E 's/^ *- host: //')"
  assert_file_matches "$ROOT/plugins/codex/network.yaml" '^      - path: /usr/local/lib/codex/bin/codex$'
}

@test "bundled-harnesses: Both harnesses run on the base (Alpine): the chain is built on alpine with every harness on, and each check runs on the result" {
  local d="$BATS_TEST_TMPDIR/proj"
  bundled_harnesses opencode claude codex
  use_bundled base alpine
  : >"$OSHBX_CFG/bases/alpine/alpine-marker"
  harness_binary opencode 'true'
  harness_binary claude 'true'
  harness_binary codex 'true'
  run oshbx "$d" opencode
  assert_success
  awk '/^docker build context: alpine-marker$/{b = 1; next}
      /^docker build context: (managed-settings.json|opencode.jsonc|managed_config.toml)$/{ok = ok || b} END{exit !ok}' "$MOCK_LOG"
  assert_file_contains "$MOCK_LOG" '^docker run --rm --network none oshbx-sandbox opencode --version$'
  assert_file_contains "$MOCK_LOG" '^docker run --rm --network none oshbx-sandbox claude --version$'
  assert_file_contains "$MOCK_LOG" '^docker run --rm --network none oshbx-sandbox codex --version$'
  run oshbx "$d" claude
  assert_success
  run oshbx "$d" codex
  assert_success
}

@test "bundled-harnesses: Both harnesses run on the base (Alpine on aarch64): the layer of Codex picks its package of aarch64 by uname -m, and names the base when it has none for it" {
  # Only the Codex layer is checked, since OpenCode comes in two architectures and the Claude layer picks as Codex does.
  # An aarch64 build would prove the binaries, and it doesn't run here.
  local f="$ROOT/plugins/codex/image/install.sh"
  assert_file_matches "$ROOT/plugins/codex/image/Dockerfile" '^COPY install\.sh /tmp/install-codex\.sh$'
  assert_file_matches "$ROOT/plugins/codex/image/Dockerfile" '^    sh /tmp/install-codex\.sh && rm /tmp/install-codex\.sh$'
  assert_file_matches "$f" 'aarch64 \| arm64\) set -- codex-linux-arm64 aarch64-unknown-linux-musl'
  assert_file_matches "$f" '\*\) set -- codex-linux-x64 x86_64-unknown-linux-musl'
  # shellcheck disable=SC2016  # a regex that grep reads
  assert_file_matches "$f" 'echo "ERROR: the layer of the codex plugin has no .*for this base: \$base'
  # npm installs the package of the build alone, so each architecture has to be named.
  assert_file_matches "$ROOT/plugins/codex/image/package.json" '"@openai/codex-linux-arm64"'
  assert_file_matches "$ROOT/plugins/codex/image/package.json" '"@openai/codex-linux-x64"'
}

# Run the jq expression $2 on the bundled configuration of $1. The plugin is named in the output.
bundled_holds() {
  echo "$1"
  run jq -e "$2" <<<"$(bundled_config "$1")"
}

@test "bundled-harnesses: Freedom inside the sandbox (No sandbox of its own): the bundled configuration of Claude Code and of Codex turns its sandbox off" {
  bundled_holds claude '.sandbox.enabled == false'
  assert_success
  run bundled_codex
  assert_line 'sandbox_mode = "danger-full-access"'
}

@test "bundled-harnesses: Freedom inside the sandbox (It acts without asking): nothing in the bundled configuration of a harness makes the agent ask" {
  bundled_holds opencode '(has("policies") | not) and ([.permissions[] | select(.effect != "allow")] | length == 0)
                          and ([.permissions[] | select(.resource == "*.env" or .resource == "*.env.*")] | length == 2)'
  assert_success
  bundled_holds claude '.permissions.defaultMode == "bypassPermissions" and .skipDangerousModePermissionPrompt == true'
  assert_success
  # Codex asks through an approval policy or its own sandbox: neither is set here.
  run bundled_codex
  assert_line 'sandbox_mode = "danger-full-access"'
  run grep -E 'approval|ask' <<<"$output"
  assert_failure
}

@test "bundled-harnesses: Freedom inside the sandbox (Each bundled rule allows): every rule in the bundled configuration of a harness allows" {
  bundled_holds opencode '(has("policies") | not) and ([.permissions[] | select(.effect != "allow")] | length == 0)'
  assert_success
  # The file of Claude Code has no rule. A rule that denies or asks fails here.
  bundled_holds claude '(.permissions // {}) | ((.deny // []) + (.ask // [])) | length == 0'
  assert_success
  # The files of Codex contain settings alone. A rule there adds a line.
  assert_equal "$CODEX_SETTINGS" "$(bundled_codex)"
}

@test "bundled-harnesses: The temporary directory and the home directory are open in every harness (What the sandbox lets it write is open): the agent edits, runs and reads under /tmp in each harness" {
  # OpenCode asks before a path outside the checkout unless a rule allows it: `*` covers /tmp and each mount too.
  bundled_holds opencode '[.permissions[] | select(.action == "external_directory")] | map(.effect + " " + .resource) == ["allow *"]'
  assert_success
  bundled_holds claude '.permissions.defaultMode == "bypassPermissions"'
  assert_success
  run bundled_codex
  assert_line 'sandbox_mode = "danger-full-access"'
}

@test "bundled-harnesses: The temporary directory and the home directory are open in every harness (The home directory is readable): the agent reads its home directory in each harness" {
  # The same rule covers /sandbox, and Claude Code doesn't let the agent read outside the checkout unless a setting oshbx leaves out says so.
  bundled_holds opencode '[.permissions[] | select(.action == "external_directory")] | map(.effect + " " + .resource) == ["allow *"]'
  assert_success
  bundled_holds claude '.permissions | keys | map(select(startswith("block"))) | length == 0'
  assert_success
  run bundled_codex
  assert_line 'sandbox_mode = "danger-full-access"'
}

@test "bundled-harnesses: Files a push sends in are readable (A file sent with the with flag): a .env file that --with sends in is read without a question" {
  bundled_holds opencode '[.permissions[] | select(.action == "read" and .effect == "allow")] | map(.resource) == ["*.env", "*.env.*"]'
  assert_success
  bundled_holds claude '.permissions.defaultMode == "bypassPermissions"'
  assert_success
  run bundled_codex
  assert_line 'sandbox_mode = "danger-full-access"'
}

@test "bundled-harnesses: The bundled configuration stands over the configuration of the user (It belongs to root): the layer of each harness writes its configuration under /etc, and the build gives it to no other user" {
  local f
  for f in "$ROOT"/plugins/{opencode,claude,codex}/image/Dockerfile; do
    echo "$f"
    run grep -E '^COPY [^ ]+ /etc/' "$f"
    assert_success
    run grep -- '--chown' "$f"
    assert_failure
  done
}

@test "bundled-harnesses: The bundled configuration stands over the configuration of the user (The place a harness reads over the configuration of a user): each file goes where its harness reads it over the configuration of a user" {
  run grep -E '^COPY opencode\.jsonc sandbox\.AGENTS\.md oshbx-instructions\.md /etc/opencode/$' "$ROOT/plugins/opencode/image/Dockerfile"
  assert_success
  run grep -E '^RUN \{ cat /tmp/CLAUDE\.md; .* >/etc/claude-code/CLAUDE\.md' "$ROOT/plugins/claude/image/Dockerfile"
  assert_success
  run grep -E '^COPY managed_config\.toml /etc/codex/$' "$ROOT/plugins/codex/image/Dockerfile"
  assert_success
}

@test "bundled-harnesses: The bundled configuration stands over the configuration of the user (The configuration of the host still adds): the bundled configuration leaves the rest to the configuration of the host" {
  bundled_holds opencode "keys == [\"\$schema\", \"instructions\", \"permissions\"]"
  assert_success
  bundled_holds claude 'keys == ["env", "permissions", "sandbox", "skipDangerousModePermissionPrompt"]'
  assert_success
  assert_equal "$CODEX_SETTINGS" "$(bundled_codex)"
}

@test "bundled-harnesses: The fixed list of MCP servers (The list is empty): the script of each bundled harness writes a list without a server where no plugin adds one" {
  local h f
  for h in $(bundled_in harness); do
    echo "plugins/$h"
    mcp_list "$h"
    run sh "$LIST_SCRIPT"
    assert_success
    [[ "${#LIST_FILES[@]}" -gt 0 && -n "$LIST_DIR" ]] || fail "plugins/$h: its script doesn't name the directory it reads and the file it writes"
    for f in "${LIST_FILES[@]}"; do assert_file_exists "$f"; done
    run listed_urls "${LIST_FILES[@]}"
    assert_success
    assert_equal '' "$output"
    # OpenCode: the deny of every server is there, with no server allowed.
    if [[ "$h" == opencode ]]; then
      run jq -c '.policies' "${LIST_FILES[0]}"
      assert_output '[{"action":"mcp.use","effect":"deny","resource":"*"}]'
    fi
  done
}

@test "bundled-harnesses: The fixed list of MCP servers (Two plugins compose the list): two plugins each add a server, and the list of each bundled harness defines both" {
  local h
  for h in $(bundled_in harness); do
    echo "plugins/$h"
    mcp_list "$h"
    mkdir -p -- "$LIST_DIR"
    fragment "$LIST_DIR" alpha
    fragment "$LIST_DIR" beta
    run sh "$LIST_SCRIPT"
    assert_success
    run listed_urls "${LIST_FILES[@]}"
    assert_output $'alpha\thttp://alpha.example/mcp\nbeta\thttp://beta.example/mcp'
    # OpenCode denies every MCP server but those of the list, by name.
    if [[ "$h" == opencode ]]; then
      run jq -c '.policies' "${LIST_FILES[0]}"
      assert_output '[{"action":"mcp.use","effect":"deny","resource":"*"},{"action":"mcp.use","effect":"allow","resource":"alpha"},{"action":"mcp.use","effect":"allow","resource":"beta"}]'
    fi
    # A fragment that isn't a JSON object ends the build.
    if [[ "$LIST_EXT" == json ]]; then
      printf '[]\n' >"$LIST_DIR/gamma.json"
      run sh "$LIST_SCRIPT"
      assert_failure
      assert_output --partial "ERROR: $LIST_DIR/gamma.json is not a JSON object"
    fi
  done
}

@test "bundled-harnesses: The fixed list of MCP servers (A later plugin replaces a server): two plugins add a server of the same file name, and the list has the definition of the one that sorts later" {
  local h
  for h in $(bundled_in harness); do
    echo "plugins/$h"
    mcp_list "$h"
    mkdir -p -- "$LIST_DIR"
    # The later plugin's layer overwrites the fragment of the earlier.
    fragment "$LIST_DIR" shared http://first.example/mcp
    fragment "$LIST_DIR" shared http://second.example/mcp
    run sh "$LIST_SCRIPT"
    assert_success
    run listed_urls "${LIST_FILES[@]}"
    assert_output $'shared\thttp://second.example/mcp'
  done
}

@test "bundled-harnesses: The fixed list of MCP servers (Its layer runs the script): the Dockerfile of each bundled harness copies the script and runs it" {
  local h
  for h in $(bundled_in harness); do
    echo "plugins/$h"
    assert_file_matches "$ROOT/plugins/$h/image/Dockerfile" "^COPY mcp-list /usr/local/lib/oshbx/mcp-list-$h\$"
    assert_file_matches "$ROOT/plugins/$h/image/Dockerfile" "^RUN sh /usr/local/lib/oshbx/mcp-list-$h\$"
  done
}

# Set CODEX_DEFS and CODEX_IDS: the two Codex list files under the temp dir of the test.
# Each server has its table in the first and its identity in the second.
codex_list_files() {
  CODEX_DEFS="$BATS_TEST_TMPDIR/codex/etc/codex/managed_config.toml"
  CODEX_IDS="$BATS_TEST_TMPDIR/codex/etc/codex/requirements.toml"
}
# Print the table of server $1 from the Codex list file $2, with the line after it.
codex_table() { grep -x -A 1 -F "[mcp_servers.\"$1\"]" "$2"; }

@test "bundled-harnesses: The fixed list of MCP servers in Codex (The list is empty): with no fragment, requirements.toml has [mcp_servers] alone and managed_config.toml no table of a server" {
  mcp_list codex
  codex_list_files
  run sh "$LIST_SCRIPT"
  assert_success
  # The settings of the layer are kept, and only requirements.toml gains the empty list.
  assert_equal "$CODEX_SETTINGS
[mcp_servers]" "$(grep -h -v -E '^[[:space:]]*(#|$)' "$CODEX_DEFS" "$CODEX_IDS")"
  run grep -x -F '[mcp_servers]' "$CODEX_DEFS"
  assert_failure
  # The layer writes requirements.toml, runs the script, and reads the configuration back.
  awk '/> *\/etc\/codex\/requirements\.toml/ { written = 1 }
        /^RUN sh \/usr\/local\/lib\/oshbx\/mcp-list-codex$/ { run = written }
        /--print-startup-config/ { ok = run } END { exit !ok }' "$ROOT/plugins/codex/image/Dockerfile"
}

@test "bundled-harnesses: The fixed list of MCP servers in Codex (Two plugins compose the list): after a run with no fragment, two plugins each add a server, and each file of the list has both" {
  local s
  mcp_list codex
  codex_list_files
  run sh "$LIST_SCRIPT"
  assert_success
  fragment "$LIST_DIR" alpha
  fragment "$LIST_DIR" beta
  run sh "$LIST_SCRIPT"
  assert_success
  for s in alpha beta; do
    run codex_table "$s" "$CODEX_DEFS"
    assert_output "[mcp_servers.\"$s\"]
url = \"http://$s.example/mcp\""
    run codex_table "$s" "$CODEX_IDS"
    assert_output "[mcp_servers.\"$s\"]
identity = { url = \"http://$s.example/mcp\" }"
  done
}

@test "bundled-harnesses: The fixed list of MCP servers in Codex (A later plugin replaces a server): two plugins add a server of the same file name, and the table and the identity have the URL of the one that sorts later" {
  mcp_list codex
  codex_list_files
  mkdir -p -- "$LIST_DIR"
  fragment "$LIST_DIR" shared http://first.example/mcp
  fragment "$LIST_DIR" shared http://second.example/mcp
  run sh "$LIST_SCRIPT"
  assert_success
  run codex_table shared "$CODEX_DEFS"
  assert_output '[mcp_servers."shared"]
url = "http://second.example/mcp"'
  run codex_table shared "$CODEX_IDS"
  assert_output '[mcp_servers."shared"]
identity = { url = "http://second.example/mcp" }'
  # One table of the server in each file.
  assert_equal 1 "$(grep -c '^\[mcp_servers' "$CODEX_DEFS")"
  assert_equal 1 "$(grep -c '^\[mcp_servers' "$CODEX_IDS")"
}

@test "bundled-harnesses: The fixed list of MCP servers in Codex (A server of stdio): a fragment with a command and no URL gets its table, and its identity with the command" {
  mcp_list codex
  codex_list_files
  mkdir -p -- "$LIST_DIR"
  printf 'command = "npx"\nargs = ["-y", "thing"]\n' >"$LIST_DIR/tools.toml"
  run sh "$LIST_SCRIPT"
  assert_success
  run codex_table tools "$CODEX_DEFS"
  assert_output $'[mcp_servers."tools"]\ncommand = "npx"'
  run codex_table tools "$CODEX_IDS"
  assert_output $'[mcp_servers."tools"]\nidentity = { command = "npx" }'
  # A fragment with neither a url nor a command ends the build.
  printf 'enabled_tools = ["a"]\n' >"$LIST_DIR/bad.toml"
  run sh "$LIST_SCRIPT"
  assert_failure
  assert_output --partial "ERROR: $LIST_DIR/bad.toml has neither a url nor a command"
}

@test "bundled-harnesses: The fixed list of MCP servers in Codex (The script runs again): with the same fragments, a second run leaves the two files as the first run wrote them" {
  local p
  mcp_list codex
  codex_list_files
  mkdir -p -- "$LIST_DIR"
  fragment "$LIST_DIR" alpha
  fragment "$LIST_DIR" beta
  run sh "$LIST_SCRIPT"
  assert_success
  for p in "$CODEX_DEFS" "$CODEX_IDS"; do cp "$p" "$p.before"; done
  run sh "$LIST_SCRIPT"
  assert_success
  for p in "$CODEX_DEFS" "$CODEX_IDS"; do
    run cmp "$p.before" "$p"
    assert_success
  done
}

@test "bundled-harnesses: The ask rules in Codex (A rule is a rule of the requirements): a plugin adds a file with a rule, and requirements.toml holds it after the identities of the fixed list" {
  mcp_list codex
  codex_list_files
  mkdir -p -- "$LIST_DIR" "$ASK_DIR"
  fragment "$LIST_DIR" alpha
  ask_fragment mine
  run sh "$LIST_SCRIPT"
  assert_success
  # The part the script writes comes after the identity of the server.
  assert_equal "# The fixed list of MCP servers

[mcp_servers.\"alpha\"]
identity = { url = \"http://alpha.example/mcp\" }

# The rules of plugins that ask

$(cat "$ASK_DIR/mine.toml")" "$(sed -n '/^# The fixed list of MCP servers$/,$p' "$CODEX_IDS")"
}

@test "bundled-harnesses: The ask rules in Codex (A file holds another table): a file of /etc/codex/ask holds a table other than [[rules.prefix_rules]], and the build stops and names the file" {
  mcp_list codex
  mkdir -p -- "$ASK_DIR"
  printf '[features]\nin_app_updates = true\n' >"$ASK_DIR/bad.toml"
  run sh "$LIST_SCRIPT"
  assert_failure
  assert_output --partial "ERROR: $ASK_DIR/bad.toml has a table other than [[rules.prefix_rules]]"
}

@test "bundled-harnesses: The ask rules in Codex (The script runs again): with the same files, a second run leaves the two files as the first run wrote them" {
  local p
  mcp_list codex
  codex_list_files
  mkdir -p -- "$LIST_DIR" "$ASK_DIR"
  fragment "$LIST_DIR" alpha
  ask_fragment mine
  run sh "$LIST_SCRIPT"
  assert_success
  for p in "$CODEX_DEFS" "$CODEX_IDS"; do cp "$p" "$p.before"; done
  run sh "$LIST_SCRIPT"
  assert_success
  for p in "$CODEX_DEFS" "$CODEX_IDS"; do
    run cmp "$p.before" "$p"
    assert_success
  done
}

@test "bundled-harnesses: The ask rules in OpenCode (A rule is a statement of policy): a plugin adds a file with a statement, and the policies of opencode.json end with it" {
  mcp_list opencode
  mkdir -p -- "$LIST_DIR" "$ASK_DIR"
  fragment "$LIST_DIR" alpha
  ask_fragment mine
  # An empty array of rules changes nothing in the policies.
  printf '[]\n' >"$ASK_DIR/none.json"
  # The array can be on lines of its own, with blank lines around it.
  printf '\n[\n  {"action": "experimental.tool.auto", "effect": "deny", "resource": "shell:zeta *"}\n]\n\n' >"$ASK_DIR/zeta.json"
  run sh "$LIST_SCRIPT"
  assert_success
  run jq -c '.policies' "${LIST_FILES[0]}"
  assert_output '[{"action":"mcp.use","effect":"deny","resource":"*"},{"action":"mcp.use","effect":"allow","resource":"alpha"},{"action":"experimental.tool.auto","effect":"deny","resource":"shell:mine *"},{"action":"experimental.tool.auto","effect":"deny","resource":"shell:zeta *"}]'
}

@test "bundled-harnesses: The ask rules in OpenCode (A file that isn't an array): a file of /etc/opencode/ask isn't a JSON array, and the build stops and names the file" {
  mcp_list opencode
  mkdir -p -- "$ASK_DIR"
  printf '{}\n' >"$ASK_DIR/bad.json"
  run sh "$LIST_SCRIPT"
  assert_failure
  assert_output --partial "ERROR: $ASK_DIR/bad.json is not a JSON array"
}

@test "bundled-harnesses: The ask rules in OpenCode (The script runs again): with the same files, a second run leaves the file as the first run wrote it" {
  mcp_list opencode
  mkdir -p -- "$LIST_DIR" "$ASK_DIR"
  fragment "$LIST_DIR" alpha
  ask_fragment mine
  run sh "$LIST_SCRIPT"
  assert_success
  cp "${LIST_FILES[0]}" "$BATS_TEST_TMPDIR/before.json"
  run sh "$LIST_SCRIPT"
  assert_success
  run cmp "$BATS_TEST_TMPDIR/before.json" "${LIST_FILES[0]}"
  assert_success
}

@test "bundled-harnesses: The ask rules a plugin adds (The place is empty): with no plugin that adds an ask rule, each list is the fixed list alone, and the layer of no harness puts a file in the place of the ask rules" {
  local h f p d
  for h in $(bundled_in harness); do
    echo "plugins/$h"
    d="$(ask_dir "$h")"
    [[ -n "$d" ]] || fail "plugins/$h has no directory of ask rules in this test: the place isn't checked"
    f="$ROOT/plugins/$h/image/Dockerfile"
    run grep -F -- "$d" "$f"
    assert_failure
    mcp_list "$h"
    # The layer doesn't copy a file over what the script writes.
    for p in "${LIST_FILES[@]}"; do
      run grep -E "^(COPY|ADD) .* ${p#"$BATS_TEST_TMPDIR/$h"}" "$f"
      assert_failure
    done
    # Claude Code reads the ask directory itself, and its script doesn't write the rules.
    [[ -n "$ASK_DIR" ]] || continue
    [[ "$ASK_DIR" == "$BATS_TEST_TMPDIR/$h$d" ]] || fail "plugins/$h: its script reads $ASK_DIR, not $d"
    run sh "$LIST_SCRIPT"
    assert_success
    # The script makes the ask directory like the list directory, and leaves it empty.
    assert_dir_exists "$ASK_DIR"
    assert_equal '' "$(ls -A "$ASK_DIR")"
    if [[ "$LIST_EXT" == json ]]; then
      run jq -c '.policies' "${LIST_FILES[0]}"
      assert_output '[{"action":"mcp.use","effect":"deny","resource":"*"}]'
    else
      codex_list_files
      assert_equal "$CODEX_SETTINGS
[mcp_servers]" "$(grep -h -v -E '^[[:space:]]*(#|$)' "$CODEX_DEFS" "$CODEX_IDS")"
    fi
  done
}

@test "bundled-harnesses: The ask rules a plugin adds (Two plugins add a rule each): two plugins add an ask rule each, and the file of the list of each harness that applies them holds both" {
  local h
  for h in $(bundled_in harness); do
    echo "plugins/$h"
    mcp_list "$h"
    [[ -n "$ASK_DIR" ]] || continue
    mkdir -p -- "$ASK_DIR"
    ask_fragment alpha
    ask_fragment beta
    run sh "$LIST_SCRIPT"
    assert_success
    run asked_rules
    assert_output $'alpha\nbeta'
  done
}

@test "bundled-harnesses: The ask rules a plugin adds (A later plugin replaces a rule): two plugins add a file of the same name, and the file of the list has the rule of the plugin that sorts later" {
  local h
  for h in $(bundled_in harness); do
    echo "plugins/$h"
    mcp_list "$h"
    [[ -n "$ASK_DIR" ]] || continue
    mkdir -p -- "$ASK_DIR"
    # The later plugin's layer overwrites the file of the earlier.
    ask_fragment shared first
    ask_fragment shared second
    run sh "$LIST_SCRIPT"
    assert_success
    run asked_rules
    assert_output 'second'
  done
}

@test "bundled-harnesses: A layer extends or overrides the bundled configuration (The place is empty): the layer of a harness puts nothing of oshbx in the place a layer extends with" {
  # The layer of a bundled agent doesn't write the list file or the places a plugin layer extends.
  run grep -E '/etc/opencode/opencode\.json([^c]|$)' "$ROOT/plugins/opencode/image/Dockerfile"
  assert_failure
  run grep -E 'managed-settings\.d|managed-mcp\.json' "$ROOT/plugins/claude/image/Dockerfile"
  assert_failure
  run grep -E '/etc/codex/(config\.toml|rules|hooks\.json)' "$ROOT/plugins/codex/image/Dockerfile"
  assert_failure
}

@test "bundled-harnesses: The settings oshbx may set (Nothing else is set): each setting in the bundled configuration of a harness is of one of the three kinds" {
  bundled_holds opencode "keys == [\"\$schema\", \"instructions\", \"permissions\"]"
  assert_success
  bundled_holds claude 'keys == ["env", "permissions", "sandbox", "skipDangerousModePermissionPrompt"]'
  assert_success
  assert_equal "$CODEX_SETTINGS" "$(bundled_codex)"
  # The build writes only the sandbox instructions into requirements.toml.
  run grep -E '> */etc/codex/requirements\.toml' "$ROOT/plugins/codex/image/Dockerfile"
  assert_success
  assert_output --regexp 'additional_developer_instructions'
  # The build reads the three files back and fails on an unknown key.
  assert_file_matches "$ROOT/plugins/codex/image/Dockerfile" 'app-server --print-startup-config --strict-config'
}

@test "bundled-harnesses: The settings oshbx may set (The pair is everywhere): each harness turns off its self-updater and its telemetry" {
  assert_file_contains "$ROOT/plugins/opencode/image/profile.sh" '^readonly OPENCODE_DISABLE_AUTOUPDATE=1$'
  # OpenCode has no telemetry to turn off: oshbx never sets OTEL_EXPORTER_OTLP_ENDPOINT.
  run grep -r -l 'OTEL_EXPORTER_OTLP_ENDPOINT=' "$ROOT/plugins/opencode" "$ROOT"/bases
  assert_failure
  bundled_holds claude '.env | .DISABLE_AUTOUPDATER == "1" and .DISABLE_TELEMETRY == "1"'
  assert_success
  run bundled_codex
  assert_line 'check_for_update_on_startup = false'
  assert_line 'in_app_updates = false'
  run grep -x -A 1 -E '^\[(analytics|feedback)\]$' "$ROOT/plugins/codex/image/managed_config.toml"
  assert_output --partial $'[analytics]\nenabled = false'
  assert_output --partial $'[feedback]\nenabled = false'
}

@test "bundled-harnesses: What a bundled harness declares (The lines of claude): its plugin.conf holds clean claude_clean, a copy line and check_image claude" {
  local conf="$ROOT/plugins/claude/plugin.conf"
  assert_file_contains "$conf" '^clean claude_clean$'
  # shellcheck disable=SC2016  # a conf line keeps its $
  assert_file_contains "$conf" '^copy ${CLAUDE_CONFIG_DIR:-$HOME/.claude} /sandbox/.local/share/claude CLAUDE.md '
}

@test "bundled-harnesses: What a bundled harness declares (The lines of codex): its plugin.conf holds clean codex_clean, a copy line, after_push codex_trust \$TARGET and check_image codex" {
  local conf="$ROOT/plugins/codex/plugin.conf"
  assert_file_contains "$conf" '^clean codex_clean$'
  # shellcheck disable=SC2016  # a conf line keeps its $
  assert_file_contains "$conf" '^copy ${CODEX_HOME:-$HOME/.codex} /sandbox/.local/share/codex config.toml '
  # shellcheck disable=SC2016  # a conf line keeps its $
  assert_file_contains "$conf" '^after_push codex_trust \$TARGET$'
  assert_file_contains "$conf" '^check_image codex$'
}

@test "bundled-harnesses: What a bundled harness declares (A checkout it can't trust): when oshbx_codex_trust fails, the warning of the push says that Codex will ask at each session, and how to trust by hand" {
  local d="$BATS_TEST_TMPDIR/proj" cfg="$HOME/.codex"
  bundled_harnesses codex
  # A directory where Codex keeps config.toml: the line of the checkout can't be written there.
  mkdir -p -- "$cfg/config.toml"
  printf 'planted\n' >"$cfg/config.toml/x"
  run oshbx "$d" push
  assert_success
  assert_output --partial "WARNING: the after_push line codex_trust of codex failed in the sandbox; the push goes on"
  assert_output --partial "Codex will ask at each session whether to trust $OSHBX_TEST_ROOT/proj. To trust it by hand, add to config.toml:"
  assert_output --partial '[projects."'"$OSHBX_TEST_ROOT/proj"'"] with trust_level = "trusted"'
}

@test "bundled-harnesses: Instructions on what the user sees (The user is on the host): sandbox.AGENTS.md says that the user is on the host, that the checkout is all they read, and where a file to show goes" {
  local f="$ROOT/lib/oshbx/sandbox.AGENTS.md"
  assert_file_contains "$f" 'The user is on the host'
  assert_file_contains "$f" 'sees only the checkout'
  assert_file_contains "$f" "To show a file, copy it into the checkout at a path git doesn't ignore"
}

@test "bundled-harnesses: Instructions on what the user sees (The directory of a plugin): sandbox.AGENTS.md leaves the directory of a plugin to its instruct lines" {
  run grep 'mcp-downloads' "$ROOT/lib/oshbx/sandbox.AGENTS.md"
  assert_failure
  assert_file_contains "$ROOT/plugins/docker-mcp/plugin.conf" '^instruct Save the files that an MCP tool gives you under /mnt/mcp-downloads\.$'
}
