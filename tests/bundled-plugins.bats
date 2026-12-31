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
# The plugin of the gateway on, with the last setup and its provider in place.
docker_mcp_on() {
  use_bundled plugin docker-mcp
  sha256sum "$OSHBX_CFG/plugins/docker-mcp/profile.yaml" >>"$OSHBX_STATE_DIR/profiles.sha256"
  touch "$OSHBX_TEST_SBOX/provider-mcp-gateway"
}
# Remove the tool $1 from PATH by replacing a directory that has it with links to its other entries.
without_tool() {
  local tool=$1 dir view
  local -a dirs=() path=()
  IFS=: read -r -a dirs <<<"$PATH"
  for dir in "${dirs[@]}"; do
    [[ -n "$dir" ]] || continue
    if [[ -e "$dir/$tool" ]]; then
      view="$BATS_TEST_TMPDIR/without-$tool/${#path[@]}"
      mkdir -p -- "$view"
      ln -s -- "$dir"/* "$view"/ && rm -f -- "$view/$tool"
      dir="$view"
    fi
    path+=("$dir")
  done
  local IFS=:
  export PATH="${path[*]}"
}
# The commands the three ask rules files under image/ name, the same list for each.
GITHUB_ASKS=(
  'git push' 'gh api'
  'gh pr close' 'gh pr comment' 'gh pr create' 'gh pr edit' 'gh pr merge' 'gh pr ready' 'gh pr reopen' 'gh pr review'
  'gh issue close' 'gh issue comment' 'gh issue create' 'gh issue delete' 'gh issue edit'
  'gh issue reopen' 'gh issue transfer'
  'gh repo archive' 'gh repo create' 'gh repo delete' 'gh repo edit' 'gh repo fork' 'gh repo rename'
  'gh release create' 'gh release delete' 'gh release upload'
  'gh secret set' 'gh workflow run'
  'gh gist create' 'gh gist delete' 'gh gist edit'
)
# Print one line per Codex rule: the tokens of its pattern, then " *" and its decision. The rule is a prefix.
codex_asks() {
  awk '/^pattern = /{ p = $0; sub(/^pattern = \[/, "", p); sub(/\]$/, "", p); gsub(/\{ token = "|" \}/, "", p); gsub(/, /, " ", p) }
    /^decision = /{ d = $0; gsub(/decision = |"/, "", d); print p " * " d }' "$1"
}
# Print the commands of the Claude Code ask rules, with " *" where a rule matches arguments after them.
claude_rules() { jq -r '.permissions.ask[] | sub("^Bash\\("; "") | sub("\\)$"; "")' "$1"; }
# Print the commands of the OpenCode statements with the effect $1, as claude_rules does.
opencode_rules() { jq -r --arg e "$1" '.[] | select(.effect == $e) | .resource | sub("^shell:"; "")' "$2"; }
# True when a rule from stdin matches the command $1: one ending in " *" also matches it with arguments.
# stdin is read to the end, or the pipe before it can break under pipefail.
names_command() {
  local r found=1
  while IFS= read -r r; do
    if [[ "$r" == *" *" ]]; then
      r="${r% *}"
      if [[ "$1" == "$r" || "$1" == "$r "* ]]; then found=0; fi
    elif [[ "$1" == "$r" ]]; then
      found=0
    fi
  done
  return "$found"
}
sorted() { printf '%s\n' "$@" | LC_ALL=C sort; }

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
  done
}

@test "bundled-plugins: The profile of the OpenAI API (The profile matches the binary): the profile gives OPENAI_API_KEY as bearer for authorization, at api.openai.com alone, to opencode and to codex" {
  local f="$ROOT/plugins/openai/profile.yaml"
  assert_equal openai "$(sed -n 's/^id://p' "$f" | tr -d ' ')"
  assert_file_matches "$f" '^    env_vars: \[OPENAI_API_KEY\]$'
  assert_file_matches "$f" '^    auth_style: bearer$'
  assert_file_matches "$f" '^    header_name: authorization$'
  assert_equal 'api.openai.com' "$(grep -E '^[[:space:]]+- host: ' "$f" | sed -E 's/^ *- host: //')"
  assert_equal "" "$(sed -n -E 's/^ *path: //p' "$f")"
  assert_file_matches "$f" '^binaries: \[/usr/local/bin/opencode, /usr/local/lib/codex/bin/codex\]$'
  assert_equal 1 "$(grep -v '^#' "$f" | grep -c OPENAI_API_KEY)"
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

@test "bundled-plugins: The mise layer (The check): mise --version ran in the final image, with no network" {
  local d="$BATS_TEST_TMPDIR/proj"
  bundled_plugins mise
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  assert_file_matches "$OSHBX_CFG/plugins/mise/image/Dockerfile" '^COPY .* /usr/local/bin/mise$'
  assert_file_matches "$OSHBX_CFG/plugins/mise/image/Dockerfile" '^COPY mise.sh /etc/profile.d/mise.sh$'
  checked_image git mise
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

@test "bundled-plugins: The tools of a repository (Nothing changed): the second push runs mise trust and no mise install" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a mise.toml
  use_bundled plugin mise
  oshbx "$d" push
  assert_file_exists "$OSHBX_TEST_ROOT/.local/share/mise/.oshbx-inputs"
  forget_calls
  run oshbx "$d" push
  assert_success
  assert_file_contains "$MOCK_LOG" '^mise trust$'
  assert_not_called '^mise install$'
}

@test "bundled-plugins: The tools of a repository (A config changed): a changed mise.toml or mise.lock runs mise trust && mise install" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a mise.toml
  use_bundled plugin mise
  oshbx "$d" push
  printf '[tools]\nnode = "22"\n' >>"$d/mise.toml"
  forget_calls
  run oshbx "$d" push
  assert_success
  assert_file_contains "$MOCK_LOG" '^mise trust$'
  assert_file_contains "$MOCK_LOG" '^mise install$'
  : >"$d/mise.lock"
  forget_calls
  run oshbx "$d" push
  assert_success
  assert_file_contains "$MOCK_LOG" '^mise trust$'
  assert_file_contains "$MOCK_LOG" '^mise install$'
}

@test "bundled-plugins: The tools of a repository (A replacement sandbox): the first push into a new sandbox runs mise trust && mise install" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a mise.toml
  use_bundled plugin mise
  oshbx "$d" push
  # A sandbox that oshbx replaced is a new one: it brings the cache back, without the record of an install.
  rm -- "$OSHBX_TEST_ROOT/.local/share/mise/.oshbx-inputs"
  forget_calls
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

@test "bundled-plugins: The tools of a repository (It fails): a failed install leaves no record, oshbx warns, says to run mise install inside the sandbox, and the push goes on" {
  local d="$BATS_TEST_TMPDIR/proj" record="$OSHBX_TEST_ROOT/.local/share/mise/.oshbx-inputs"
  ready proj a mise.toml
  use_bundled plugin mise
  export MOCK_MISE_FAIL=1
  run oshbx "$d" push
  assert_success
  assert_output --partial "could not install the tools of the repository with mise; run 'mise install' inside the sandbox"
  assert_output --partial 'WARNING: the after_push line mise of mise failed in the sandbox; the push goes on'
  assert_output --partial 'pushed: main at '
  assert_file_not_exists "$record"
  unset MOCK_MISE_FAIL
  forget_calls
  run oshbx "$d" push
  assert_success
  assert_file_contains "$MOCK_LOG" '^mise trust$'
  assert_file_contains "$MOCK_LOG" '^mise install$'
  assert_file_exists "$record"
}

@test "bundled-plugins: The download hosts (The hosts): every host of the plugin's network.yaml is in the policy of the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" hosts
  bundled_plugins mise
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  hosts="$(grep -E '^ *- host: ' "$OSHBX_CFG/plugins/mise/network.yaml" | sed -E 's/^ *- host: //' | LC_ALL=C sort)"
  assert_equal "$hosts" "$(grep -E '^ *- host: ' "$(assembled_policy)" | sed -E 's/^ *- host: //' | LC_ALL=C sort)"
}

@test "bundled-plugins: The download hosts (A mirror): the policy holds the mirror and none of the hosts the file came with" {
  local d="$BATS_TEST_TMPDIR/proj" mine="$OSHBX_CFG/plugins/mise/network.yaml"
  bundled_plugins mise
  harness_binary a 'true'
  printf 'mise_tools:\n  name: a mirror of our own\n  endpoints:\n    - host: packages.example.org\n' >"$mine"
  trust mise
  run oshbx "$d"
  assert_success
  assert_equal 'packages.example.org' "$(grep -E '^ *- host: ' "$(assembled_policy)" | sed -E 's/^ *- host: //')"
}

# The plugin $1 on, and a session of proj whose command writes a file into each sandbox directory that follows,
# as an install would. The sandbox reports x86_64 on the libc of the machine.
cached_session() {
  local dir body=''
  ready proj a
  export MOCK_PLATFORM=x86_64
  use_bundled plugin "$1"
  shift
  for dir; do body+="mkdir -p \"\$OSHBX_TEST_ROOT/$dir\"; echo kept >\"\$OSHBX_TEST_ROOT/$dir/notes\"; "; done
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a "$body"
  oshbx "$BATS_TEST_TMPDIR/proj" push
  run oshbx "$BATS_TEST_TMPDIR/proj"
}
# A replacement of the sandbox of proj starts with each directory $2.. that the plugin $1 caches.
cache_comes_back() {
  local d="$BATS_TEST_TMPDIR/proj" dir
  local -a archives
  cached_session "$@"
  assert_success
  for dir in "${@:2}"; do
    archives=("$OSHBX_STATE_DIR/$(sb_name "$d").state/sandbox/$dir."*.tzst)
    # One archive, for the platform of the sandbox.
    assert_equal 1 "${#archives[@]}"
    assert_equal kept "$(saved "${archives[0]}" notes)"
    rm -rf -- "${OSHBX_TEST_ROOT:?}/$dir"
  done
  # Without its marker the sandbox is laid out again at its next start, and the caches go in first.
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  for dir in "${@:2}"; do assert_file_contains "$OSHBX_TEST_ROOT/$dir/notes" kept; done
  # The session wrote the files the cache brought back, so there was nothing to save.
  assert_not_called 'oshbx pack'
}
# The upload of the checkout comes in the log before the after_push call of the plugin $1.
after_upload() {
  local n upload_at
  n="$(sb_name "$BATS_TEST_TMPDIR/proj")"
  run grep -n "^openshell sandbox upload $n .*upload/proj /sandbox " "$MOCK_LOG"
  assert_success
  upload_at=${output%%:*}
  run grep -n "^openshell sandbox exec --no-login-shell $n -- sh -c <text> oshbx $1 " "$MOCK_LOG"
  assert_success
  ((upload_at < ${output%%:*}))
}

@test "bundled-plugins: The environment of a uv project (A repository with a lock): uv sync --locked ran in the sandbox, after the upload" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a uv.lock
  use_bundled plugin uv
  run oshbx "$d" push
  assert_success
  assert_file_contains "$MOCK_LOG" '^uv sync$'
  assert_file_contains "$MOCK_LOG" '^uv --locked$'
  after_upload uv
}

@test "bundled-plugins: The environment of a uv project (No lock): nothing of the kind runs" {
  local d="$BATS_TEST_TMPDIR/proj"
  bundled_plugins uv
  run oshbx "$d" push
  assert_success
  assert_not_called '^uv '
}

@test "bundled-plugins: The environment of a uv project (It fails): oshbx warns, says to run uv sync inside the sandbox, and the push goes on" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a uv.lock
  use_bundled plugin uv
  export MOCK_UV_FAIL=1
  run oshbx "$d" push
  assert_success
  assert_output --partial "could not install the dependencies of the repository with uv; run 'uv sync' inside the sandbox"
  assert_output --partial 'WARNING: the after_push line uv of uv failed in the sandbox; the push goes on'
  assert_output --partial 'pushed: main at '
}

@test "bundled-plugins: The environment of a uv project (The sandbox has no uv): oshbx warns that the sandbox has no uv, and the push goes on" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a uv.lock
  use_bundled plugin uv
  without_tool uv
  run oshbx "$d" push
  assert_success
  assert_output --partial 'the sandbox has no uv, so the dependencies of the repository are not installed'
  assert_output --partial 'WARNING: the after_push line uv of uv failed in the sandbox; the push goes on'
  assert_output --partial 'pushed: main at '
  assert_not_called '^uv '
}

@test "bundled-plugins: The network rules of uv (The hosts): every host of the plugin's network.yaml is in the policy of the sandbox, under the keys of uv and bound to /usr/local/bin/uv" {
  local d="$BATS_TEST_TMPDIR/proj" f="$OSHBX_CFG/plugins/uv/network.yaml" hosts keys
  bundled_plugins uv
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  hosts="$(grep -E '^ *- host: ' "$f" | sed -E 's/^ *- host: //' | LC_ALL=C sort)"
  assert_equal "$hosts" "$(grep -E '^ *- host: ' "$(assembled_policy)" | sed -E 's/^ *- host: //' | LC_ALL=C sort)"
  keys="$(grep -c '^[a-z0-9_-]*:' "$f")"
  ((keys > 0))
  assert_equal "$keys" "$(grep -c '^uv_' "$f")"
  assert_file_matches "$f" '^    - path: /usr/local/bin/uv$'
  assert_file_matches "$(assembled_policy)" '/usr/local/bin/uv$'
}

@test "bundled-plugins: The cache of uv (A replacement sandbox): a replacement sandbox on the same platform starts with what the caches hold" {
  assert_equal $'/sandbox/.cache/uv\n/sandbox/.local/share/uv' "$(sed -n 's/^cache //p' "$ROOT/plugins/uv/plugin.conf")"
  cache_comes_back uv .cache/uv .local/share/uv
}

@test "bundled-plugins: The environment of a pnpm project (A repository with a lock): pnpm install --frozen-lockfile ran in the sandbox, after the upload" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a pnpm-lock.yaml
  use_bundled plugin pnpm
  run oshbx "$d" push
  assert_success
  assert_file_contains "$MOCK_LOG" '^pnpm install$'
  assert_file_contains "$MOCK_LOG" '^pnpm --frozen-lockfile$'
  after_upload pnpm
}

@test "bundled-plugins: The environment of a pnpm project (No lock): nothing of the kind runs" {
  local d="$BATS_TEST_TMPDIR/proj"
  bundled_plugins pnpm
  run oshbx "$d" push
  assert_success
  assert_not_called '^pnpm '
}

@test "bundled-plugins: The environment of a pnpm project (It fails): oshbx warns, says to run pnpm install inside the sandbox, and the push goes on" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a pnpm-lock.yaml
  use_bundled plugin pnpm
  export MOCK_PNPM_FAIL=1
  run oshbx "$d" push
  assert_success
  assert_output --partial "could not install the dependencies of the repository with pnpm; run 'pnpm install' inside the sandbox"
  assert_output --partial 'WARNING: the after_push line pnpm of pnpm failed in the sandbox; the push goes on'
  assert_output --partial 'pushed: main at '
}

@test "bundled-plugins: The environment of a pnpm project (The sandbox has no pnpm): oshbx warns that the sandbox has no pnpm, and the push goes on" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a pnpm-lock.yaml
  use_bundled plugin pnpm
  without_tool pnpm
  run oshbx "$d" push
  assert_success
  assert_output --partial 'the sandbox has no pnpm, so the dependencies of the repository are not installed'
  assert_output --partial 'WARNING: the after_push line pnpm of pnpm failed in the sandbox; the push goes on'
  assert_output --partial 'pushed: main at '
  assert_not_called '^pnpm '
}

@test "bundled-plugins: The network rules of pnpm (The hosts): every host of the plugin's network.yaml is in the policy of the sandbox, under the keys of pnpm and bound to /usr/local/bin/pnpm" {
  local d="$BATS_TEST_TMPDIR/proj" f="$OSHBX_CFG/plugins/pnpm/network.yaml" hosts keys
  bundled_plugins pnpm
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  hosts="$(grep -E '^ *- host: ' "$f" | sed -E 's/^ *- host: //' | LC_ALL=C sort)"
  assert_equal "$hosts" "$(grep -E '^ *- host: ' "$(assembled_policy)" | sed -E 's/^ *- host: //' | LC_ALL=C sort)"
  keys="$(grep -c '^[a-z0-9_-]*:' "$f")"
  ((keys > 0))
  assert_equal "$keys" "$(grep -c '^pnpm_' "$f")"
  assert_file_matches "$f" '^    - path: /usr/local/bin/pnpm$'
  assert_file_matches "$(assembled_policy)" '/usr/local/bin/pnpm$'
}

@test "bundled-plugins: The uv layer (The check): uv --version ran in the final image, with no network" {
  local d="$BATS_TEST_TMPDIR/proj" layer="$OSHBX_CFG/plugins/uv/image/Dockerfile"
  bundled_plugins uv
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  checked_image git uv
  # One image for each libc, and the one for the libc of the base gives the executable.
  assert_file_matches "$layer" '^FROM ghcr[.]io/astral-sh/uv:[0-9.]+-alpine(@sha256:[0-9a-f]{64})? AS uv-musl$'
  assert_file_matches "$layer" '^FROM ghcr[.]io/astral-sh/uv:[0-9.]+(@sha256:[0-9a-f]{64})? AS uv-glibc$'
  assert_file_matches "$layer" '^      cp "/usr/local/src/uv-[$]libc" /usr/local/bin/uv && /usr/local/bin/uv --version && break; \\$'
}

@test "bundled-plugins: The pnpm layer (The check): pnpm --version ran in the final image, with no network" {
  local d="$BATS_TEST_TMPDIR/proj" layer="$OSHBX_CFG/plugins/pnpm/image/Dockerfile"
  bundled_plugins pnpm
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  checked_image git pnpm
  # One install for each libc, and the stage whose node runs on the base gives the executable.
  assert_equal 2 "$(grep -c '^COPY package.json package-lock.json \.npmrc \./$' "$layer")"
  assert_equal 2 "$(grep -c '^RUN npm ci --ignore-scripts$' "$layer")"
  # The stage whose node runs on the base gives the executable.
  assert_file_matches "$layer" '^      cp "/usr/local/src/node-[$]libc" /usr/local/bin/node && /usr/local/bin/node --version \\$'
  assert_file_matches "$layer" '^      && cp "/usr/local/src/pnpm-[$]libc/[$]exe/pnpm" /usr/local/bin/pnpm && break; \\$'
}

@test "bundled-plugins: The lock file of the pnpm layer (Renovate updates pnpm): each executable is a dependency, not an optional one, and the lock file has an entry for each" {
  local dir name
  # Renovate regenerates the lock file, and one optional dependency drops out of it. Renovate does not say so.
  for dir in "$ROOT"/plugins/*/image; do
    [[ -f "$dir/package-lock.json" ]] || continue
    run jq -e 'has("optionalDependencies")' "$dir/package.json"
    [[ "$status" -ne 0 ]] || fail "$dir declares optional dependencies"
    while read -r name; do
      run jq -e --arg name "$name" '.packages["node_modules/\($name)"]' "$dir/package-lock.json"
      [[ "$status" -eq 0 ]] || fail "the lock file of $dir has no entry for $name"
    done < <(jq -r '.dependencies | keys[]' "$dir/package.json")
  done
}

@test "bundled-plugins: The cache of pnpm (A replacement sandbox): a replacement sandbox on the same platform starts with what the cache holds" {
  assert_equal /sandbox/.local/share/pnpm "$(sed -n 's/^cache //p' "$ROOT/plugins/pnpm/plugin.conf")"
  cache_comes_back pnpm .local/share/pnpm
}

@test "bundled-plugins: The environment of an npm project (A repository with a lock): npm ci ran in the sandbox, after the upload" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a package-lock.json
  use_bundled plugin npm
  run oshbx "$d" push
  assert_success
  assert_file_contains "$MOCK_LOG" '^npm ci$'
  after_upload npm
}

@test "bundled-plugins: The environment of an npm project (No lock): nothing of the kind runs" {
  local d="$BATS_TEST_TMPDIR/proj"
  bundled_plugins npm
  run oshbx "$d" push
  assert_success
  assert_not_called '^npm '
}

@test "bundled-plugins: The environment of an npm project (It fails): oshbx warns, says to run npm ci inside the sandbox, and the push goes on" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a package-lock.json
  use_bundled plugin npm
  export MOCK_NPM_FAIL=1
  run oshbx "$d" push
  assert_success
  assert_output --partial "could not install the dependencies of the repository with npm; run 'npm ci' inside the sandbox"
  assert_output --partial 'WARNING: the after_push line npm of npm failed in the sandbox; the push goes on'
  assert_output --partial 'pushed: main at '
}

@test "bundled-plugins: The environment of an npm project (The sandbox has no npm): oshbx warns that the sandbox has no npm, and the push goes on" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a package-lock.json
  use_bundled plugin npm
  without_tool npm
  run oshbx "$d" push
  assert_success
  assert_output --partial 'the sandbox has no npm, so the dependencies of the repository are not installed'
  assert_output --partial 'WARNING: the after_push line npm of npm failed in the sandbox; the push goes on'
  assert_output --partial 'pushed: main at '
  assert_not_called '^npm '
}

@test "bundled-plugins: The network rules of npm (The hosts): every host of the plugin's network.yaml is in the policy of the sandbox, under the keys of npm and bound to /usr/local/bin/node" {
  local d="$BATS_TEST_TMPDIR/proj" f="$OSHBX_CFG/plugins/npm/network.yaml" hosts keys
  bundled_plugins npm
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  hosts="$(grep -E '^ *- host: ' "$f" | sed -E 's/^ *- host: //' | LC_ALL=C sort)"
  assert_equal "$hosts" "$(grep -E '^ *- host: ' "$(assembled_policy)" | sed -E 's/^ *- host: //' | LC_ALL=C sort)"
  keys="$(grep -c '^[a-z0-9_-]*:' "$f")"
  ((keys > 0))
  assert_equal "$keys" "$(grep -c '^npm_' "$f")"
  assert_file_matches "$f" '^    - path: /usr/local/bin/node$'
  assert_file_matches "$(assembled_policy)" '/usr/local/bin/node$'
}

@test "bundled-plugins: The npm layer (The check): npm --version ran in the final image, with no network" {
  local d="$BATS_TEST_TMPDIR/proj" layer="$OSHBX_CFG/plugins/npm/image/Dockerfile"
  bundled_plugins npm
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  checked_image git npm
  # The files of npm come from one stage, and node from the one that runs on the base.
  assert_file_matches "$layer" '^COPY --from=npm /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/npm$'
  assert_file_matches "$layer" '^RUN ln -sf \.\./lib/node_modules/npm/bin/npm-cli\.js /usr/local/bin/npm \\$'
  assert_file_matches "$layer" '^    --mount=type=bind,from=node-glibc,source=/usr/local/bin/node,target=/usr/local/src/node-glibc \\$'
}

@test "bundled-plugins: The cache of npm (A replacement sandbox): a replacement sandbox on the same platform starts with what the cache holds" {
  assert_equal /sandbox/.npm/_cacache "$(sed -n 's/^cache //p' "$ROOT/plugins/npm/plugin.conf")"
  cache_comes_back npm .npm/_cacache
}

@test "bundled-plugins: The install stays in the sandbox (A repository that doesn't ignore it): git in the sandbox ignores the directory of the install, a pull leaves it out and the next push keeps it" {
  local row plugin lock dir d s
  for row in 'uv|uv.lock|.venv' 'pnpm|pnpm-lock.yaml|node_modules' 'npm|package-lock.json|node_modules'; do
    IFS='|' read -r plugin lock dir <<<"$row"
    echo "plugin: $plugin"
    d="$BATS_TEST_TMPDIR/$plugin"
    ready "$plugin" a "$lock"
    use_bundled plugin "$plugin"
    s="$(sb "$d")"
    run oshbx "$d" push
    assert_success
    assert_file_matches "$s/.git/info/exclude" "^/$dir\$"
    # The command of the session writes a file under the directory, as an install does.
    harness_binary a "mkdir -p '$s/$dir' && echo kept >'$s/$dir/installed'"
    run oshbx "$d"
    assert_success
    run git -C "$s" status --porcelain
    assert_output ''
    run oshbx "$d" pull
    assert_success
    assert_not_exists "$d/$dir"
    run oshbx "$d" push
    assert_success
    assert_file_contains "$s/$dir/installed" kept
  done
}

@test "bundled-plugins: The openspec layer (The binary runs): openspec --version ran in the final image, with no network, and with telemetry off" {
  local d="$BATS_TEST_TMPDIR/proj"
  bundled_plugins openspec
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  checked_image git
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

@test "bundled-plugins: The credentials in the keychain (The tool is missing): the plugin returns 1, and the setup says to set another default" {
  local d="$BATS_TEST_TMPDIR/proj"
  credential_profile keychain-macos
  without_tool security
  run oshbx "$d" setup
  assert_equal 1 "$status"
  assert_output --partial 'ERROR: the plugin keychain-macos gives no ZAI_CODING_PLAN_API_KEY for profile two: store it where'
  assert_output --partial "make it the default: 'oshbx plugins enable pass', then 'oshbx plugins credential default pass'"
  assert_not_called '^security '
  assert_not_called 'provider create --name two'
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
  # A link to a directory of the home directory: oshbx follows it and copies what it names.
  mkdir -p -- "$HOME/my-skills/y"
  skill_md="$HOME/my-skills/y/SKILL.md"
  printf '# y\n' >"$skill_md"
  ln -s "$HOME/my-skills" "$skills"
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
  assert_output --partial "WARNING: no $HOME/.agents/skills on the host, so the sandbox runs without it"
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

@test "bundled-plugins: The Docker driver plugin (No plugin that mounts): a session builds the image chain with Docker and creates the sandbox without making a volume and without passing a driver configuration" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  printf 'persist /sandbox/.local/share/tools\n' | conf_plugin tools
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker build --label oshbx.inputs='
  assert_not_called '^docker volume'
  assert_not_called 'openshell sandbox create .*--driver-config-json'
}

@test "bundled-plugins: The Podman driver plugin (Podman instead of Docker): a session builds the image chain and creates the sandbox through podman, with no driver configuration when no plugin mounts a volume" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  plugins_off docker
  use_bundled plugin podman
  export MOCK_GATEWAY_DRIVER=podman
  printf 'persist /sandbox/.local/share/tools\n' | conf_plugin tools
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  assert_file_contains "$MOCK_LOG" '^podman build --label oshbx.inputs='
  assert_not_called '^podman volume'
  assert_not_called 'openshell sandbox create .*--driver-config-json'
  assert_not_called '^docker '
}

@test "bundled-plugins: The Podman driver plugin (A plugin that mounts): oshbx prepares the volume through podman and passes a driver configuration keyed podman" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  plugins_off docker
  use_bundled plugin podman
  export MOCK_GATEWAY_DRIVER=podman
  printf 'mount shared-tools /mnt/tools\n' | conf_plugin mine
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  assert_file_contains "$MOCK_LOG" '^podman volume create --label openshell.ai/sandbox-attachable=true --label openshell.ai/sandbox-attachable-workspace=default shared-tools$'
  assert_file_matches "$MOCK_LOG" '^openshell sandbox create .*--driver-config-json \{"podman":\{"mounts":\[\{"type":"volume","source":"shared-tools","target":"/mnt/tools","read_only":false\}'
  assert_equal "$(mount_entry shared-tools /mnt/tools)" "$(mounts)"
  assert_not_called '^docker '
}

@test "bundled-plugins: The Podman driver plugin (Docker and Podman on): oshbx stops and names the two" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  use_bundled plugin podman
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'two driver plugins are on: docker and podman both hold a driver line'
}

@test "bundled-plugins: The GitHub layer (The check): gh --version ran in the final image, with no network, and the update notifier is off" {
  local d="$BATS_TEST_TMPDIR/proj" layer="$OSHBX_CFG/plugins/github/image"
  ready proj
  github_on
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  checked_image git gh
  assert_file_matches "$layer/Dockerfile" '^ENV GH_NO_UPDATE_NOTIFIER=1$'
  assert_file_matches "$layer/Dockerfile" '^COPY profile.sh /etc/profile.d/github.sh$'
  assert_file_contains "$layer/profile.sh" '^readonly GH_NO_UPDATE_NOTIFIER=1$'
}

@test "bundled-plugins: Git takes its token from gh (A push): gh auth setup-git ran in the sandbox, and git there reads the SSH spellings of GitHub as HTTPS" {
  local d="$BATS_TEST_TMPDIR/proj" exec='^openshell sandbox exec --no-login-shell \S+ -- '
  ready proj a
  github_on
  harness_binary gh true
  export GIT_CONFIG_GLOBAL="$BATS_TEST_TMPDIR/gitconfig"
  run oshbx "$d" push
  assert_success
  refute_output --partial WARNING
  assert_file_matches "$MOCK_LOG" "${exec}sh -c <text> oshbx github_git\$"
  assert_equal $'git@github.com:\nssh://git@github.com/' "$(git config --global --get-all url.https://github.com/.insteadOf)"
}

@test "bundled-plugins: Git takes its token from gh (The plugin is off): gh didn't run in the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  harness_binary gh true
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
  assert_output --partial "could not set git up for GitHub; run 'gh auth setup-git' in the sandbox"
  assert_output --partial 'WARNING: the after_push line github_git of github failed in the sandbox; the push goes on'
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
  stub_harness a
  use_bundled base alpine
  use_bundled plugin docker
  harness_binary a 'true'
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
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  assert_file_matches "$MOCK_LOG" '^openshell sandbox create .*--provider github'
  plugins_off github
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

@test "bundled-plugins: The profile of GitHub comes with the plugin (Nothing else): the plugin has its layer with the three files of its ask rules, profile.yaml, plugin.conf, sandbox.sh and README.md alone" {
  assert_equal $'README.md\nimage\nimage/Dockerfile\nimage/github.claude.json\nimage/github.codex.toml\nimage/github.opencode.json\nimage/profile.sh\nplugin.conf\nprofile.yaml\nsandbox.sh' \
    "$(find "$ROOT/plugins/github" -mindepth 1 | sed 's|.*/github/||' | LC_ALL=C sort)"
}

@test "bundled-plugins: The github plugin asks before a write on GitHub (A write asks): each file of the plugin makes its harness ask before each command of the list, and has a rule for these alone" {
  local c f="$ROOT/plugins/github/image" claude=() codex=() opencode=()
  for c in "${GITHUB_ASKS[@]}"; do
    claude+=("Bash($c)" "Bash($c *)")
    codex+=("$c * prompt-user")
    opencode+=("experimental.tool.auto deny shell:$c *")
  done
  assert_equal "$(sorted "${claude[@]}")" "$(jq -r '.permissions.ask[]' "$f/github.claude.json" | LC_ALL=C sort)"
  assert_equal "$(sorted "${codex[@]}")" "$(codex_asks "$f/github.codex.toml" | LC_ALL=C sort)"
  assert_equal "$(sorted "${opencode[@]}")" "$(jq -r '.[] | "\(.action) \(.effect) \(.resource)"' "$f/github.opencode.json" | LC_ALL=C sort)"
  # Codex: one table per rule, and every header is the same.
  assert_equal "${#GITHUB_ASKS[@]}" "$(grep -c '^\[' "$f/github.codex.toml")"
  assert_equal '[[rules.prefix_rules]]' "$(grep '^\[' "$f/github.codex.toml" | LC_ALL=C sort -u)"
}

@test "bundled-plugins: The github plugin asks before a write on GitHub (A read asks nothing): a read of gh matches no rule of each file" {
  local c f="$ROOT/plugins/github/image"
  for c in 'gh pr view' 'gh pr list'; do
    if claude_rules "$f/github.claude.json" | names_command "$c"; then fail "Claude Code asks before $c"; fi
    if codex_asks "$f/github.codex.toml" | sed 's/ prompt-user$//' | names_command "$c"; then fail "Codex asks before $c"; fi
    if opencode_rules deny "$f/github.opencode.json" | names_command "$c"; then fail "OpenCode asks before $c"; fi
  done
}

@test "bundled-plugins: The github plugin asks before a write on GitHub (The plugin is off): no layer of another plugin copies into the three directories, so with the plugin off no harness has the rules" {
  local f
  for f in "$ROOT"/plugins/*/image/Dockerfile; do
    [[ "$f" != "$ROOT/plugins/github/image/Dockerfile" ]] || continue
    echo "${f#"$ROOT/"}"
    run grep -E 'managed-settings\.d|/etc/(codex|opencode)/ask' "$f"
    assert_failure
  done
}

@test "bundled-plugins: The github plugin holds its ask rules alone (Only the plugin holds the rules): no rule in the bundled configuration of a harness names gh or git push, and the plugin has a file of ask rules for each harness" {
  local f
  run grep -E 'Bash\(gh |shell:gh |"gh"|git push' "$ROOT/plugins/opencode/image/opencode.jsonc" \
    "$ROOT/plugins/claude/image/managed-settings.json" "$ROOT/plugins/codex/image/managed_config.toml" \
    "$ROOT/plugins/codex/image/requirements.toml"
  assert_failure
  for f in github.claude.json github.codex.toml github.opencode.json; do
    assert_file_exists "$ROOT/plugins/github/image/$f"
  done
}

@test "bundled-plugins: The layer of the github plugin copies its ask rules (The rules reach each harness): the Dockerfile copies a file into the directory of each harness, then runs each script of the fixed list" {
  local f="$ROOT/plugins/github/image/Dockerfile" readback
  # Each copy follows the one before, and the line that runs the scripts comes next.
  # shellcheck disable=SC2016  # the text is what the Dockerfile says
  assert_equal 'COPY github.claude.json /etc/claude-code/managed-settings.d/github.json
COPY github.codex.toml /etc/codex/ask/github.toml
COPY github.opencode.json /etc/opencode/ask/github.json
RUN set -e; for s in /usr/local/lib/oshbx/mcp-list-*; do [ -f "$s" ] || continue; sh "$s"; done' "$(grep -A 3 -m 1 '^COPY github\.claude\.json' "$f")"
  # After the scripts, the layer reads the Codex configuration back. The command is on the line after its RUN.
  readback="command -v codex >/dev/null || exit 0; exec codex app-server --print-startup-config --strict-config"
  assert_equal "RUN --mount=type=tmpfs,target=/check HOME=/check TMPDIR=/check CODEX_HOME=/check \\
    sh -c '$readback'" "$(grep -A 1 '^RUN --mount=type=tmpfs,target=/check HOME=/check TMPDIR=/check CODEX_HOME=/check' "$f")"
  assert [ "$(grep -n -m 1 '^RUN --mount=type=tmpfs,target=/check HOME=/check' "$f" | cut -d: -f1)" -gt "$(grep -n -m 1 'mcp-list-\*' "$f" | cut -d: -f1)" ]
}

@test "bundled-plugins: The profile of the Docker MCP Gateway comes with the plugin (The plugin is on): oshbx setup imports the profile, goes on without a token in pass, and gives the provider the token once it is there" {
  local d="$BATS_TEST_TMPDIR/proj"
  pass_profile
  use_bundled plugin docker-mcp
  pass_entry "$HOME/.password-store"
  export MOCK_PASS_TOKEN=t0k3n
  run oshbx "$d" setup
  assert_success
  assert_output --partial '==> profile import: mcp-gateway'
  assert_output --partial '==> provider create: mcp-gateway'
  assert_output --partial 'ERROR: missing pass entry openshell/MCP_GATEWAY_AUTH_TOKEN'
  assert_output --partial '==> no MCP_GATEWAY_AUTH_TOKEN for profile mcp-gateway: the credential is optional'
  assert_file_matches "$MOCK_LOG" '^  MCP_GATEWAY_AUTH_TOKEN=.+$'
  pass_entry "$HOME/.password-store" MCP_GATEWAY_AUTH_TOKEN
  forget_calls
  run oshbx "$d" setup
  assert_success
  refute_output --partial 'the credential is optional'
  assert_file_contains "$MOCK_LOG" '^pass show openshell/MCP_GATEWAY_AUTH_TOKEN$'
  assert_file_contains "$MOCK_LOG" '^  MCP_GATEWAY_AUTH_TOKEN=t0k3n$'
  run grep t0k3n <<<"$output"
  assert_failure
}

@test "bundled-plugins: The profile of the Docker MCP Gateway comes with the plugin (The plugin is off): oshbx setup asks OpenShell nothing about mcp-gateway, and a sandbox gets no provider of the gateway" {
  local d="$BATS_TEST_TMPDIR/proj"
  pass_profile
  pass_entry "$HOME/.password-store"
  export MOCK_PASS_TOKEN=t0k3n
  run oshbx "$d" setup
  assert_success
  refute_output --partial mcp-gateway
  run grep mcp-gateway "$MOCK_LOG"
  assert_failure
  git -C "$d" commit -q --allow-empty -m init
  stub_harness a
  use_bundled base alpine
  use_bundled plugin docker
  harness_binary a 'true'
  forget_calls
  run oshbx "$d"
  assert_success
  assert_file_matches "$MOCK_LOG" '^openshell sandbox create '
  run grep -- '--provider mcp-gateway' "$MOCK_LOG"
  assert_failure
}

@test "bundled-plugins: The profile of the Docker MCP Gateway comes with the plugin (The plugin turned off after a setup): the session says to run oshbx setup, and the sandbox made after that gets no provider of the gateway" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  docker_mcp_on
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  assert_file_matches "$MOCK_LOG" '^openshell sandbox create .*--provider mcp-gateway'
  plugins_off docker-mcp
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
  refute_output --partial mcp-gateway
  run grep mcp-gateway "$MOCK_LOG"
  assert_failure
  forget_calls
  run oshbx "$d"
  assert_success
  assert_file_matches "$MOCK_LOG" '^openshell sandbox create '
  run grep -- '--provider mcp-gateway' "$MOCK_LOG"
  assert_failure
}

@test "bundled-plugins: The profile of the Docker MCP Gateway comes with the plugin (The profile matches the binaries): the profile gives MCP_GATEWAY_AUTH_TOKEN as bearer for authorization, as optional, at host.openshell.internal on port 8811, to claude, codex and opencode, and names no value" {
  local f="$ROOT/plugins/docker-mcp/profile.yaml"
  assert_equal mcp-gateway "$(sed -n 's/^id://p' "$f" | tr -d ' ')"
  assert_file_matches "$f" '^    env_vars: \[MCP_GATEWAY_AUTH_TOKEN\]$'
  assert_file_matches "$f" '^    required: false$'
  assert_file_matches "$f" '^    auth_style: bearer$'
  assert_file_matches "$f" '^    header_name: authorization$'
  assert_equal host.openshell.internal "$(sed -nE 's/^ +- host: //p' "$f")"
  assert_equal 8811 "$(sed -nE 's/^ +port: //p' "$f")"
  assert_file_matches "$f" '^binaries: \[/usr/local/bin/claude, /usr/local/bin/codex, /usr/local/bin/opencode\]$'
  assert_equal 1 "$(grep -v '^#' "$f" | grep -c MCP_GATEWAY_AUTH_TOKEN)"
}

@test "bundled-plugins: The profile of the Docker MCP Gateway comes with the plugin (Nothing else): the plugin has its layer, profile.yaml, plugin.conf and README.md alone" {
  assert_equal $'README.md\nimage\nimage/Dockerfile\nimage/MCP_GATEWAY.claude.json\nimage/MCP_GATEWAY.codex.toml\nimage/MCP_GATEWAY.opencode.json\nplugin.conf\nprofile.yaml' \
    "$(find "$ROOT/plugins/docker-mcp" -mindepth 1 | sed 's|.*/docker-mcp/||' | LC_ALL=C sort)"
}

@test "bundled-plugins: The mount of docker-mcp (The mount): /mnt/mcp-downloads of the sandbox is the volume docker-mcp-downloads, mounted read-only" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  docker_mcp_on
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  assert_equal "$(mount_entry docker-mcp-downloads /mnt/mcp-downloads true)" "$(mounts)"
}

@test "bundled-plugins: The layer of docker-mcp (No other file changes): the Dockerfile copies its three files into the directories of the fixed list and runs the scripts" {
  local f="$ROOT/plugins/docker-mcp/image/Dockerfile"
  # shellcheck disable=SC2016  # the text is what the Dockerfile says
  assert_equal 'COPY MCP_GATEWAY.opencode.json /etc/opencode/mcp/MCP_GATEWAY.json
COPY MCP_GATEWAY.claude.json /etc/claude-code/mcp/MCP_GATEWAY.json
COPY MCP_GATEWAY.codex.toml /etc/codex/mcp/MCP_GATEWAY.toml
RUN set -e; for s in /usr/local/lib/oshbx/mcp-list-*; do [ -f "$s" ] || continue; sh "$s"; done' "$(grep -E '^(COPY|ADD|RUN) ' "$f")"
}

@test "bundled-plugins: The layer of docker-mcp (The server in OpenCode): the file the layer copies defines MCP_GATEWAY as remote, with a bearer header from the variable and no OAuth" {
  local f="$ROOT/plugins/docker-mcp/image/MCP_GATEWAY.opencode.json"
  assert_equal remote "$(jq -r .type "$f")"
  assert_equal 'http://host.openshell.internal:8811/mcp' "$(jq -r .url "$f")"
  assert_equal 'Bearer {env:MCP_GATEWAY_AUTH_TOKEN}' "$(jq -r '.headers.Authorization' "$f")"
  assert_equal false "$(jq -r .oauth "$f")"
}

@test "bundled-plugins: The layer of docker-mcp (The server in Claude Code): the file the layer copies defines MCP_GATEWAY as http, with a bearer header from the variable" {
  local f="$ROOT/plugins/docker-mcp/image/MCP_GATEWAY.claude.json"
  assert_equal http "$(jq -r .type "$f")"
  assert_equal 'http://host.openshell.internal:8811/mcp' "$(jq -r .url "$f")"
  assert_equal "Bearer \${MCP_GATEWAY_AUTH_TOKEN}" "$(jq -r '.headers.Authorization' "$f")"
}

@test "bundled-plugins: The layer of docker-mcp (The server in Codex): the file the layer copies has the URL of the gateway and reads the token from MCP_GATEWAY_AUTH_TOKEN" {
  local f="$ROOT/plugins/docker-mcp/image/MCP_GATEWAY.codex.toml"
  run grep -v '^[[:space:]]*#' "$f"
  assert_output 'url = "http://host.openshell.internal:8811/mcp"
bearer_token_env_var = "MCP_GATEWAY_AUTH_TOKEN"
tool_timeout_sec = 300'
}

@test "bundled-plugins: The limit of a call of docker-mcp (The limit in OpenCode): the fragment the layer copies sets timeout.execution to 300000 milliseconds" {
  assert_equal 300000 "$(jq -r .timeout.execution "$ROOT/plugins/docker-mcp/image/MCP_GATEWAY.opencode.json")"
}

@test "bundled-plugins: The limit of a call of docker-mcp (The limit in Claude Code): the fragment the layer copies sets timeout to 300000 milliseconds" {
  assert_equal 300000 "$(jq -r .timeout "$ROOT/plugins/docker-mcp/image/MCP_GATEWAY.claude.json")"
}

@test "bundled-plugins: The limit of a call of docker-mcp (The limit in Codex): the fragment the layer copies sets tool_timeout_sec to 300" {
  assert_file_matches "$ROOT/plugins/docker-mcp/image/MCP_GATEWAY.codex.toml" '^tool_timeout_sec = 300$'
}

@test "bundled-plugins: The limit of a call of docker-mcp (One limit): the three fragments give the same number of seconds" {
  local d="$ROOT/plugins/docker-mcp/image" oc cl cx
  oc=$(($(jq -r .timeout.execution "$d/MCP_GATEWAY.opencode.json") / 1000))
  cl=$(($(jq -r .timeout "$d/MCP_GATEWAY.claude.json") / 1000))
  cx="$(sed -n 's/^tool_timeout_sec = //p' "$d/MCP_GATEWAY.codex.toml")"
  assert_equal "$oc $oc $oc" "$oc $cl $cx"
}

@test "bundled-plugins: The gateway allows every tool (No rule): the profile has no rules and no deny_rules" {
  run grep -E '^[[:space:]]*(rules|deny_rules):' "$ROOT/plugins/docker-mcp/profile.yaml"
  assert_failure
}

@test "bundled-plugins: The instruction of docker-mcp (The lines): the plugin.conf holds both instruct lines" {
  local conf="$ROOT/plugins/docker-mcp/plugin.conf"
  assert_file_contains "$conf" '^instruct Save the files that an MCP tool gives you under /mnt/mcp-downloads\.$'
  assert_file_contains "$conf" "^instruct The user can't open /mnt/mcp-downloads: to show them a file, copy it into the checkout\.$"
}

@test "bundled-plugins: The endpoint of the gateway (The endpoint): the profile names host.openshell.internal on 8811 at /mcp with protocol mcp, and sets no allowed_ips" {
  local profile="$ROOT/plugins/docker-mcp/profile.yaml"
  assert_file_contains "$profile" '^  - host: host.openshell.internal$'
  assert_file_contains "$profile" '^    port: 8811$'
  assert_file_contains "$profile" '^    path: /mcp$'
  assert_file_contains "$profile" '^    protocol: mcp$'
  run grep 'allowed_ips' "$profile"
  assert_failure
}

@test "bundled-plugins: A token the gateway doesn't require (The credential of the profile): the credential of the profile has required: false" {
  assert_file_contains "$ROOT/plugins/docker-mcp/profile.yaml" '^    required: false$'
}

@test "bundled-plugins: The Docker driver plugin (Optional Docker driver): with the plugin off and from= set, oshbx creates a sandbox without docker and without a driver configuration" {
  local d="$BATS_TEST_TMPDIR/proj" name
  ready proj
  plugins_off docker
  printf 'from=ghcr.io/example/sandbox:latest\n' >>"$OSHBX_CFG/config"
  MOCK_PROFILES=import oshbx "$BATS_TEST_TMPDIR" setup
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  name="$(sb_name "$d")"
  assert_file_matches "$MOCK_LOG" "^openshell sandbox create .*--name $name "
  assert_not_called '^docker '
  run grep -- '--driver-config-json' "$MOCK_LOG"
  assert_failure
}
