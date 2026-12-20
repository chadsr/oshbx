#!/usr/bin/env bash
# shellcheck source=../../tests/test_helper.bash
# The suite's helper without common_setup, which puts the mocks first on PATH.
source "$(cd -- "${BASH_SOURCE[0]%/*}" && pwd)/../../tests/test_helper.bash"
DRIVER="${OPENSHELL_COMPUTE_DRIVER:-docker}"
# For plugin_group.
# shellcheck source=../../lib/oshbx/plugin.sh
. "$ROOT/lib/oshbx/plugin.sh"

# A file that skipped would pass without running.
real_tools() {
  [[ "$(command -v "$DRIVER")" != "$TESTS_DIR/bin/$DRIVER" ]] || fail "the mock $DRIVER is first on PATH"
  "$DRIVER" info >/dev/null 2>&1 || fail "$DRIVER doesn't run"
}

# A digest of one architecture puts a binary of x86_64 in an image built on a Mac, and Rosetta hides it from the builds.
arm64_refs() {
  local ref index
  while IFS= read -r ref; do
    # Each driver reads the registry with its own command. A Mac with Docker Desktop has no skopeo.
    case "$DRIVER" in
    docker) index="$("$DRIVER" buildx imagetools inspect --raw "$ref")" ;;
    # Podman refuses a reference with a tag and a digest.
    *) index="$("$DRIVER" manifest inspect "$(sed -E 's/:[^/:]+@/@/' <<<"$ref")")" ;;
    esac
    jq -e '[.manifests[]?.platform | .os == "linux" and .architecture == "arm64"] | any' <<<"$index" \
      >/dev/null ||
      {
        echo "ERROR: $ref has no linux/arm64, which a build on a Mac needs: pin the digest of its index" >&2
        return 1
      }
  done < <(grep -ohE '[^ ="]+@sha256:[0-9a-f]{64}' "$ROOT"/bases/*/Dockerfile \
    "$ROOT"/plugins/*/image/Dockerfile | sort -u)
}

# The bundled plugins of a group.
in_group() {
  local dir
  for dir in "$ROOT"/plugins/*; do
    if [[ "$(plugin_group "$dir")" == "$1" ]]; then echo "${dir##*/}"; fi
  done
}

# The base, then the layer of each plugin: every plugin, or those of a group alone.
stages() {
  local dir
  echo "$ROOT/bases/$1"
  for dir in "$ROOT"/plugins/*/image; do
    [[ -f "$dir/Dockerfile" ]] || continue
    [[ -z "${2:-}" || "$(plugin_group "${dir%/image}")" == "$2" ]] || continue
    echo "$dir"
  done | LC_ALL=C sort
}

sandbox_text() {
  local f
  for f in "$ROOT"/plugins/*/sandbox.sh; do [[ ! -f "$f" ]] || cat "$f"; done
  cat "$ROOT/lib/oshbx/sandbox.sh"
}

build() {
  local -a arg=()
  local stage="$STAGES/$3"
  # Follow links as cp_follow does in the build of oshbx.
  mkdir -- "$stage" && cp -RL "$1/." "$stage/"
  [[ -z "${2:-}" ]] || arg=(--build-arg "BASE=$2")
  "$DRIVER" build "${arg[@]}" -t "$3" "$stage"
}

# Builds the base and the layers that `stages` names for $2, or for the group in $3, each on the one before.
# CHAIN_TAG is the tag of the last and CHAIN_TAGS every tag, as one line.
chain() {
  local dir n=0 prev='' tags=()
  while IFS= read -r dir; do
    n=$((n + 1))
    echo "==> ${dir#"$ROOT"/}"
    build "$dir" "$prev" "$1-$n"
    tags+=("$1-$n")
    prev="$1-$n"
  done < <(stages "$2" "${3:-}")
  export CHAIN_TAG=$prev
  export CHAIN_TAGS="${tags[*]}"
}

# The fixed list of MCP servers of each plugin that runs an agent, with its file and the command that lists it.
# bats loads this file inside a function.
declare -gA LIST_DIR=([opencode]=/etc/opencode/mcp [claude]=/etc/claude-code/mcp [codex]=/etc/codex/mcp)
declare -gA LIST_FILE=(
  [opencode]=/etc/opencode/opencode.json
  [claude]=/etc/claude-code/managed-mcp.json
  [codex]=/etc/codex/requirements.toml
)
json_empty='jq -e "[.. | objects | select(has(\"url\") or has(\"command\"))] | length == 0"'
# The list of Codex is empty without a table of a server: [mcp_servers] alone allows none.
# shellcheck disable=SC2034  # the tests read it
declare -gA LIST_EMPTY=(
  [opencode]="$json_empty"
  [claude]="$json_empty"
  [codex]='! grep -q "^\[mcp_servers\."'
)
declare -gA LIST_CMD=([opencode]='opencode mcp list' [claude]='claude mcp list' [codex]='codex mcp list')
declare -gA LIST_EXT=([opencode]=json [claude]=json [codex]=toml)
declare -gA FRAGMENT=(
  [opencode]='{"type": "remote", "url": "http://127.0.0.1:9/mcp"}'
  [claude]='{"type": "http", "url": "http://127.0.0.1:9/mcp"}'
  # A server of stdio for Codex, so that its identity by command runs here.
  [codex]='command = "cat"'
)
# Where the agent of each plugin plants a server. Run before the command that lists.
plant_opencode() {
  f="$HOME/.config/opencode/opencode.json"
  mkdir -p "${f%/*}"
  echo '{"mcp":{"servers":{"planted":{"type":"remote","url":"http://127.0.0.1:9/mcp"}}}}' >"$f"
}
plant_claude() {
  f="${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json"
  mkdir -p "${f%/*}"
  echo '{"mcpServers":{"planted":{"type":"http","url":"http://127.0.0.1:9/mcp"}}}' >"$f"
}
plant_codex() {
  f="$CODEX_HOME/config.toml"
  printf '[mcp_servers.planted]\nurl = "http://127.0.0.1:9/mcp"\n' >"$f"
}
rows() { printf '%s\n' "${!LIST_FILE[@]}" | LC_ALL=C sort; }
# shellcheck disable=SC2034  # the tests read it
PINNED=(
  HOME=/sandbox
  DO_NOT_TRACK=1
  OPENCODE_DISABLE_AUTOUPDATE=1
  CLAUDE_CONFIG_DIR=/sandbox/.local/share/claude
  CODEX_HOME=/sandbox/.local/share/codex
  OPENSPEC_TELEMETRY=0
)

# In the image $1, the fixed list of $2 belongs to root, a server its agent plants there isn't in the output of
# the command that lists its servers, and each name after it is.
mcp_list_of() {
  local tag="$1" who="$2" out listed name
  shift 2
  "$DRIVER" run --rm --network none "$tag" sh -c '
    f=$1
    [ -f "$f" ] || { echo "ERROR: missing: $f" >&2; exit 1; }
    [ "$(stat -c %u "$f")" = 0 ] && [ ! -w "$f" ] ||
      { echo "ERROR: the user of the image can change $f" >&2; exit 1; }' oshbx "${LIST_FILE[$who]}" || return 1
  # The plant and the lists run in one container, so the planted file is there when the agent lists.
  # The list command of OpenCode reads an empty registry in a location it hasn't seen. The retries run in it.
  out="$("$DRIVER" run --rm --network none "$tag" sh -c '
eval "$1"
for try in 1 2 3 4 5; do
  out="$($2)"
  case "$out" in *"$3"*) break ;; esac
  sleep 2
done
echo "$out"' oshbx "$(declare -f "plant_$who"); plant_$who" "${LIST_CMD[$who]}" "${1:-}")" || true
  # A line that says disabled doesn't count as listed. Codex prints that word for a server that's switched off.
  listed="$(grep -v disabled <<<"$out" || true)"
  [[ "$listed" != *planted* ]] || {
    echo "ERROR: $who loads a server its agent planted: $out" >&2
    return 1
  }
  for name in "$@"; do
    [[ "$listed" == *"$name"* ]] || {
      echo "ERROR: $who doesn't list $name: $out" >&2
      return 1
    }
  done
}

# The image of $TAG with a second plugin for MCP, on the RUN line that the README of opencode gives.
mcp_extra() {
  local row line
  line="$(grep -m1 -F 'for s in /usr/local/lib/oshbx/mcp-list-*' "$ROOT/plugins/opencode/README.md")" || {
    echo "ERROR: the README of the opencode plugin doesn't give the RUN line that runs the scripts of the list" >&2
    return 1
  }
  mkdir -p -- "$STAGES/mcp-extra/image"
  {
    echo 'ARG BASE'
    # shellcheck disable=SC2016  # Docker expands this
    echo 'FROM ${BASE}'
    echo 'USER root'
    while IFS= read -r row; do
      printf '%s\n' "${FRAGMENT[$row]}" >"$STAGES/mcp-extra/image/extra.$row.${LIST_EXT[$row]}"
      echo "COPY extra.$row.${LIST_EXT[$row]} ${LIST_DIR[$row]}/extra.${LIST_EXT[$row]}"
    done < <(rows)
    echo "$line"
    echo 'USER 1000'
  } >"$STAGES/mcp-extra/image/Dockerfile"
  build "$STAGES/mcp-extra/image" "$TAG" "$PREFIX-extra"
  export EXTRA="$PREFIX-extra"
}

# Fails when the file $1 of the image $2 differs from the file $3, byte for byte.
same_in_image() {
  "$DRIVER" run --rm --network none "$2" cat "$1" | cmp -s - "$3" || fail "$1 in the image differs from its plugin"
}

# The containers of this file that the driver still has, or its images.
mine() {
  if [[ "$1" == images ]]; then
    # Podman lists an image built here under localhost/.
    "$DRIVER" image ls --format '{{.Repository}}:{{.Tag}}' 2>/dev/null | grep -E "(^|/)$PREFIX" || true
  else
    "$DRIVER" ps -a --format '{{.Names}}' 2>/dev/null | grep "^$CONTAINERS" || true
  fi
}

teardown_file() {
  local left
  [[ -n "${PREFIX:-}" ]] || return 0
  # The containers go first. They keep their images.
  mine names | xargs -r "$DRIVER" rm -f >/dev/null 2>&1 || true
  mine images | xargs -r "$DRIVER" image rm -f >/dev/null 2>&1 || true
  left="$(mine names)$(mine images)"
  rm -rf -- "$STAGES"
  [[ -z "$left" ]] || fail "left behind: $(tr '\n' ' ' <<<"$left")"
}
