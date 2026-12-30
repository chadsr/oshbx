#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
bats_require_minimum_version 1.5.0

setup_file() {
  real_tools
  # The tags and the container names of this file. teardown_file removes whatever starts with them.
  PREFIX="oshbx-check:$$-"
  CONTAINERS="oshbx-check-$$-"
  STAGES="$(mktemp -d)"
  export PREFIX CONTAINERS STAGES
  arm64_refs || fail "an image pinned by digest has no linux/arm64"
  # Every image the tests read is built here, once.
  chain "$PREFIX-all" alpine
  TAG=$CHAIN_TAG
  STAGE_TAGS=$CHAIN_TAGS
  chain "$PREFIX-alone" alpine harness
  ALONE=$CHAIN_TAG
  mcp_extra
  export TAG ALONE EXTRA STAGE_TAGS
}

@test "sandbox-image: An image a sandbox still runs from it: the driver refuses to remove the image of a stopped container" {
  local tag n=0
  local -a tags
  # oshbx removes images without -f and relies on this refusal, which only Docker gives.
  [[ "$DRIVER" == docker ]] || skip "Podman removes without -f the image of a container that never ran"
  read -ra tags <<<"$STAGE_TAGS"
  for tag in "${tags[@]}"; do
    # setup_file builds the base once per chain, so one image has two tags. Docker untags an image that keeps a tag.
    [[ "$("$DRIVER" image inspect -f '{{len .RepoTags}}' "$tag")" == 1 ]] || continue
    n=$((n + 1))
    "$DRIVER" create --name "$CONTAINERS$n" "$tag" true >/dev/null
    run "$DRIVER" image rm "$tag"
    [[ "$status" != 0 ]] || fail "$DRIVER removed the image of a stopped container: oshbx relies on its refusal"
    "$DRIVER" rm "$CONTAINERS$n" >/dev/null
  done
}

@test "sandbox-image: the home of the user of the image and /tmp are writable" {
  run "$DRIVER" run --rm --network none "$TAG" sh -c '
    for d in . .config .cache .local .local/share .local/state; do
      [ -w "$HOME/$d" ] || { echo "ERROR: not writable by the user of the image: $HOME/$d" >&2; exit 1; }
    done
    [ -w /tmp ] || { echo "ERROR: /tmp is not writable by the user of the image, and the agents write their temporary files there" >&2; exit 1; }'
  assert_success
}

@test "sandbox-image: The user of the image: it is a number" {
  run "$DRIVER" image inspect -f '{{.Config.User}}' "$TAG"
  assert_success
  [[ "$output" =~ ^[0-9]+(:[0-9]+)?$ ]] ||
    fail "the user of the image is '$output', not a number: set USER in the base or the last layer"
}

@test "sandbox-image: A layer adds a harness or a tool: the configuration of a harness is under /etc and belongs to root" {
  # Covers "(Root-owned configuration)" and both scenarios of "The bundled configuration stands over the
  # configuration of the user." In each, the file is where the agent reads it, and belongs to root.
  run "$DRIVER" run --rm --network none "$TAG" sh -c '
    for d in /etc/opencode /etc/opencode/mcp /etc/opencode/opencode.json /etc/opencode/opencode.jsonc \
      /etc/opencode/sandbox.AGENTS.md /etc/opencode/oshbx-instructions.md /etc/opencode/ask /etc/claude-code \
      /etc/claude-code/CLAUDE.md /etc/claude-code/mcp /etc/claude-code/managed-mcp.json \
      /etc/claude-code/managed-settings.json /etc/claude-code/managed-settings.d /etc/codex \
      /etc/codex/mcp /etc/codex/ask /etc/codex/managed_config.toml /etc/codex/requirements.toml \
      /etc/profile.d/*.sh \
      /etc/claude-code/managed-settings.d/github.json /etc/codex/ask/github.toml /etc/opencode/ask/github.json; do
      [ -e "$d" ] || { echo "ERROR: missing: $d" >&2; exit 1; }
      [ "$(stat -c %u "$d")" = 0 ] && [ ! -w "$d" ] ||
        { echo "ERROR: the user of the image can change $d" >&2; exit 1; }
    done'
  assert_success
}

@test "sandbox-image: no file under the home of Codex belongs to root" {
  # The volume for the sessions of Codex comes from the image: nothing under its CODEX_HOME can belong to root.
  run "$DRIVER" run --rm --network none "$TAG" sh -c '
    [ -z "$(find /sandbox/.local/share/codex -user root)" ] ||
      { echo "ERROR: a file under /sandbox/.local/share/codex belongs to root, and the sessions of Codex fail there" >&2
        exit 1; }'
  assert_success
}

@test "sandbox-image: the fixed list of MCP servers in the image is the file of its plugin" {
  local who
  while IFS= read -r who; do
    same_in_image "${LIST_DIR[$who]}/MCP_GATEWAY.${LIST_EXT[$who]}" "$TAG" \
      "$ROOT/plugins/docker-mcp/image/MCP_GATEWAY.$who.${LIST_EXT[$who]}"
  done < <(rows)
}

@test "sandbox-image: the ask rules of github in the image are the files of its plugin" {
  local in_image mine
  while IFS=' ' read -r in_image mine; do
    same_in_image "$in_image" "$TAG" "$ROOT/plugins/github/image/$mine"
  done <<<'/etc/claude-code/managed-settings.d/github.json github.claude.json
/etc/codex/ask/github.toml github.codex.toml
/etc/opencode/ask/github.json github.opencode.json'
}

@test "sandbox-image: the fixed list of Codex ends with the rules of github" {
  # Codex and OpenCode read their rules in the file of their fixed list, where its script wrote them at the end.
  "$DRIVER" run --rm --network none "$TAG" cat /etc/codex/requirements.toml >"$STAGES/requirements.toml"
  tail -c "$(($(wc -c <"$ROOT/plugins/github/image/github.codex.toml")))" "$STAGES/requirements.toml" |
    cmp -s - "$ROOT/plugins/github/image/github.codex.toml" ||
    fail "/etc/codex/requirements.toml doesn't end with the rules of github"
}

@test "sandbox-image: the policies of OpenCode end with the rules of github" {
  "$DRIVER" run --rm --network none "$TAG" cat /etc/opencode/opencode.json |
    jq -e --slurpfile rules "$ROOT/plugins/github/image/github.opencode.json" \
      '.policies[-($rules[0] | length):] == $rules[0]' >/dev/null ||
    fail "the policies of /etc/opencode/opencode.json don't end with the rules of github"
}

@test "sandbox-image: Pinned variables: every shell of the image has them" {
  local shell pin
  local -a argv
  for shell in 'sh -c' 'bash -lc' 'bash -ic'; do
    read -r -a argv <<<"$shell"
    # bash -i without a tty writes to stderr, and the two streams of a container can interleave once `run` merges them.
    run --separate-stderr "$DRIVER" run --rm --network none "$TAG" "${argv[@]}" env
    [[ "$status" == 0 ]] || fail "a shell of the image did not start as $shell"
    for pin in "${PINNED[@]}"; do
      grep -qxF "$pin" <<<"$output" || fail "a shell of the image started as $shell has not $pin"
    done
  done
}

@test "sandbox-image: Pinned variables: a login shell of the image doesn't let a profile override them" {
  local pin
  for pin in "${PINNED[@]}"; do
    run "$DRIVER" run --rm --network none "$TAG" bash -lc "${pin%%=*}=x"
    [[ "$output" == *'readonly variable'* ]] ||
      fail "a login shell of the image lets ${pin%%=*} be overridden"
  done
}

@test "sandbox-image: A layer builds on every base: the binary of each tool runs in the image" {
  local tool
  for tool in git opencode claude codex mise openspec uv pnpm npm; do
    run "$DRIVER" run --rm --network none "$TAG" "$tool" --version
    [[ "$status" == 0 ]] || fail "$tool --version fails in the image"
  done
}

@test "sandbox-image: Contents of a base (A command of an agent): the GNU tools answer, and make, curl, jq and rg are on the PATH of the base alone" {
  # The first tag of the chain is the base alone. The package ripgrep installs rg alone.
  run "$DRIVER" run --rm --network none "${STAGE_TAGS%% *}" sh -c '
    check() { echo "ERROR: $1" >&2; exit 1; }
    [ "$(printf "ab\n" | grep -Po "(?<=a)b")" = b ] || check "grep -P gives no lookbehind"
    [ "$(printf "a\nb\n" | sed -n "0,/b/p" | tr "\n" " ")" = "a b " ] || check "sed -n 0,/b/p prints nothing"
    yesterday="$(date -d yesterday +%F)" && [ "$yesterday" = "$(date -d "1 day ago" +%F)" ] ||
      check "date -d yesterday gives ${yesterday-}"
    awk "BEGIN{a[1][2]=1}" || check "awk has no array in an array"
    for t in make curl jq rg; do command -v "$t" >/dev/null || check "$t is not on the PATH"; done'
  assert_success
}

@test "sandbox-image: A base with glibc: the layers of uv, pnpm and npm build on an image with glibc, and their tools run there" {
  local glibc p tool tools
  # The image with glibc that the layer of openspec pins, by the digest of its index.
  glibc="$(grep -ohE 'node:[0-9.]+-trixie-slim@sha256:[0-9a-f]{64}' "$ROOT/plugins/openspec/image/Dockerfile" | sort -u)"
  [[ "$(grep -c . <<<"$glibc")" == 1 ]] || fail "the layer of openspec names no trixie-slim image, or more than one"
  for p in uv pnpm npm; do
    # The two of JavaScript bring node of their own.
    case $p in uv) tools=uv ;; *) tools="$p node" ;; esac
    # teardown_file removes the image with the others of this file.
    build "$ROOT/plugins/$p/image" "$glibc" "$PREFIX-glibc-$p" || fail "the layer of $p doesn't build on trixie-slim"
    for tool in $tools; do
      run "$DRIVER" run --rm --network none "$PREFIX-glibc-$p" "$tool" --version
      [[ "$status" == 0 ]] || fail "$tool --version fails in the layer of $p on trixie-slim"
    done
  done
}

@test "sandbox-image: the tools keep to the directories the conf caches: uv cache dir, uv python dir, pnpm store path and npm config get cache print a path under the home of the sandbox" {
  local out cache
  local -a uv=()
  # HOME is /sandbox in a sandbox, as the pinned variables of the image say. The image has no such directory, so root makes it.
  where() { "$DRIVER" run --rm --network none --user 0 -e HOME=/sandbox "$TAG" sh -c 'mkdir -p "$HOME" && exec "$@"' oshbx "$@"; }
  read -r -a uv <<<"$(sed -n 's/^cache //p' "$ROOT/plugins/uv/plugin.conf")"
  out="$(where uv cache dir)" || fail "uv cache dir fails in the image"
  [[ "$out" == "${uv[0]}" ]] || fail "uv cache dir prints $out, and the conf caches ${uv[0]}"
  out="$(where uv python dir)" || fail "uv python dir fails in the image"
  [[ "$out" == "${uv[1]}"/* ]] || fail "uv python dir prints $out, and the conf caches ${uv[1]}"
  cache="$(sed -n 's/^cache //p' "$ROOT/plugins/pnpm/plugin.conf")"
  out="$(where pnpm store path)" || fail "pnpm store path fails in the image"
  [[ "$out" == "$cache"/* ]] || fail "pnpm store path prints $out, and the conf caches $cache"
  cache="$(sed -n 's/^cache //p' "$ROOT/plugins/npm/plugin.conf")"
  out="$(where npm config get cache)" || fail "npm config get cache fails in the image"
  # npm names the directory its cache is in.
  [[ "$cache" == "$out"/* ]] || fail "npm config get cache prints $out, and the conf caches $cache"
}

@test "sandbox-image: every plugin that runs an agent has a row for its fixed list of MCP servers" {
  local who row
  while IFS= read -r who; do
    [[ -n "${LIST_FILE[$who]:-}" ]] || fail "plugins/$who has no row in this file: its fixed list isn't checked"
  done < <(in_group harness)
  while IFS= read -r row; do
    [[ " $(in_group harness | tr '\n' ' ')" == *" $row "* ]] ||
      fail "this file has a row for $row, which isn't a plugin that runs an agent"
  done < <(rows)
}

@test "sandbox-image: the fixed list of MCP servers has no server where no plugin adds one" {
  # A list without a server, as "The fixed list of MCP servers" wants. That each layer ran its list script shows
  # "the policies of OpenCode end with the rules of github" below.

  # A call of the driver that fails must fail the check too.
  set -o pipefail
  local row
  while IFS= read -r row; do
    "$DRIVER" run --rm --network none "$ALONE" cat "${LIST_FILE[$row]}" | sh -c "${LIST_EMPTY[$row]}" ||
      fail "the fixed list of $row has a server where no plugin adds one"
  done < <(rows)
}

@test "sandbox-image: a harness doesn't load a server its agent planted" {
  local row
  while IFS= read -r row; do
    mcp_list_of "$ALONE" "$row"
  done < <(rows)
}

@test "bundled-harnesses: A layer extends or overrides the bundled configuration (The place is empty): nothing of oshbx is in the place a layer extends with" {
  # The directories a plugin adds a file to are empty, and the files a later layer overrides with aren't there.
  run "$DRIVER" run --rm --network none "$ALONE" sh -c '
    for d in /etc/claude-code/managed-settings.d /etc/claude-code/mcp /etc/codex/ask /etc/codex/mcp \
      /etc/opencode/ask /etc/opencode/mcp; do
      [ -z "$(ls -A "$d")" ] || { echo "ERROR: $d holds a file" >&2; exit 1; }
    done
    for f in /etc/codex/config.toml /etc/codex/rules /etc/codex/hooks.json; do
      [ ! -e "$f" ] || { echo "ERROR: $f is in the image" >&2; exit 1; }
    done'
  assert_success
}

@test "sandbox-image: a second plugin for MCP: every harness lists the server of each plugin" {
  local row
  while IFS= read -r row; do
    mcp_list_of "$TAG" "$row" MCP_GATEWAY
    mcp_list_of "$EXTRA" "$row" MCP_GATEWAY extra
  done < <(rows)
}

@test "sandbox-image: the sandbox side runs under the sh of the image" {
  local format out id want
  for format in sha1 sha256; do
    out="$(sandbox_text | "$DRIVER" run --rm -i --network none "$TAG" sh -c '
      cat >/tmp/oshbx-sandbox.sh
      sh -n /tmp/oshbx-sandbox.sh || exit 1
      mkdir /tmp/repo && cd /tmp/repo && git init -q --object-format="$1" .
      git -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
      text="$(cat /tmp/oshbx-sandbox.sh)"
      sh -c "$text" oshbx has-checkout "$PWD"
      sh -c "$text" oshbx tree "$PWD"
      sh -c "$text" oshbx marker hello && sh -c "$text" oshbx marker-read
      mkdir /sandbox/.oshbx-sync && git bundle create /sandbox/.oshbx-sync/repo.bundle HEAD
      mkdir /tmp/copy && sh -c "$text" oshbx prepare /tmp/copy main FETCH_HEAD "$1" &&
        git -C /tmp/copy rev-parse --show-object-format HEAD' oshbx "$format")"
    id='[0-9a-f]{40}'
    [[ "$format" == sha1 ]] || id='[0-9a-f]{64}'
    want="^yes"$'\n'"$id"$'\n'"hello"$'\n'"$format"$'\n'"$id"'$'
    [[ "$out" =~ $want ]] || {
      echo "ERROR: the sandbox side did not run as expected under the sh of the image, for a repository in the" \
        "$format form:" >&2
      echo "$out" >&2
      return 1
    }
  done
}

@test "sandbox-image: Instruction lines (A plugin with a line): with docker-mcp on, the instruction file of each harness holds its heading and its lines" {
  local file
  for file in /etc/opencode/oshbx-instructions.md /etc/claude-code/CLAUDE.md /etc/codex/requirements.toml; do
    run "$DRIVER" run --rm --network none "$TAG" sh -c 'f=$1; grep -qF "## docker-mcp" "$f" &&
      grep -qF "Save the files that an MCP tool gives you under /mnt/mcp-downloads." "$f" &&
      grep -qF "copy it into the checkout" "$f"' sh "$file"
    assert_success
  done
}

@test "sandbox-image: Instruction lines (No line): with docker-mcp off, no instruction file of a harness holds a line of it" {
  run "$DRIVER" run --rm --network none "$ALONE" sh -c '
    for f in /etc/opencode/oshbx-instructions.md /etc/claude-code/CLAUDE.md /etc/codex/requirements.toml; do
      [ ! -e "$f" ] || ! grep -qF "docker-mcp" "$f" || { echo "ERROR: $f names docker-mcp" >&2; exit 1; }
    done'
  assert_success
}
