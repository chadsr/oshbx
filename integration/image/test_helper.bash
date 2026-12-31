#!/usr/bin/env bash
# shellcheck source=../../tests/test_helper.bash
# The suite's helper without common_setup, which puts the mocks first on PATH.
source "$(cd -- "${BASH_SOURCE[0]%/*}" && pwd)/../../tests/test_helper.bash"
DRIVER="${OPENSHELL_COMPUTE_DRIVER:-docker}"
# For plugin_group, and for stage_dockerfile, which writes the one Dockerfile as oshbx does.
# shellcheck source=../../lib/oshbx/plugin.sh
. "$ROOT/lib/oshbx/plugin.sh"
# shellcheck source=../../lib/oshbx/compute_driver.sh
. "$ROOT/lib/oshbx/compute_driver.sh"
die() { fail "$*"; }

# It fails rather than skips, since a file that is skipped passes without running.
real_tools() {
  [[ "$(command -v "$DRIVER")" != "$TESTS_DIR/bin/$DRIVER" ]] || fail "the mock $DRIVER is first on PATH"
  "$DRIVER" info >/dev/null 2>&1 || fail "$DRIVER doesn't run"
}

# Every image pinned by digest needs linux/arm64, or a build on a Mac runs an x86_64 binary under Rosetta.
arm64_refs() {
  local ref index
  while IFS= read -r ref; do
    # Each driver reads the registry with its own command, since a Mac has no skopeo.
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

# Print the bundled plugins in group $1.
in_group() {
  local dir
  for dir in "$ROOT"/plugins/*; do
    if [[ "$(plugin_group "$dir")" == "$1" ]]; then echo "${dir##*/}"; fi
  done
}

# Print the base $1, then the layer of every plugin or of group $2 alone.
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

# Build the layer in $2 on the image $1, as the chain of that image and the layer in one Dockerfile, and tag it $3.
layer_on_image() {
  local layer="$STAGES/$3/layer-1"
  mkdir -p -- "$STAGES/$3/layer-0" "$layer"
  echo "FROM $1" >"$STAGES/$3/layer-0/Dockerfile"
  # Follow links as cp_follow does in the build of oshbx.
  cp -RL "$2/." "$layer/"
  {
    stage_dockerfile 0 "$STAGES/$3/layer-0/Dockerfile"
    stage_dockerfile 1 "$2/Dockerfile"
  } >"$STAGES/$3/Dockerfile"
  "$DRIVER" build -t "$3" "$STAGES/$3"
}

# Build the chain that `stages` names, base $2 then each layer of group $3 alone, in one Dockerfile and one build.
# CHAIN_TAG is its tag.
chain() {
  local dir n=0 with_lines=()
  # Each layer that starts sessions takes the lines of every plugin of the chain, as instructions_file gives them.
  mapfile -t with_lines < <(stages "$2" "${3:-}" | sed -n 's#/image$##; s#.*/##p')
  mkdir -p -- "$STAGES/$1"
  while IFS= read -r dir; do
    echo "==> ${dir#"$ROOT"/}"
    mkdir -- "$STAGES/$1/layer-$n"
    # Follow links as cp_follow does in the build of oshbx.
    cp -RL "$dir/." "$STAGES/$1/layer-$n/"
    if [[ "$(plugin_group "${dir%/image}")" == harness ]]; then
      instructions_text "${with_lines[@]}" >"$STAGES/$1/layer-$n/oshbx-instructions.md"
    fi
    stage_dockerfile "$n" "$dir/Dockerfile" >>"$STAGES/$1/Dockerfile"
    n=$((n + 1))
  done < <(stages "$2" "${3:-}")
  "$DRIVER" build -t "$1" "$STAGES/$1"
  export CHAIN_TAG=$1
}

# The instruction lines of the plugins named, under a heading each, as instructions_file of oshbx writes them.
instructions_text() {
  local name
  for name in "$@"; do
    [[ -f "$ROOT/plugins/$name/plugin.conf" ]] || continue
    awk -v name="$name" '/^instruct[[:space:]]/ {
      sub(/^instruct[[:space:]]+/, "")
      if (!h) { printf "## %s\n\n", name; h = 1 }
      print
      t = 1
    } END { if (t) printf "\n" }' "$ROOT/plugins/$name/plugin.conf"
  done
}

# Where the fixed list of MCP servers of each plugin is, and the command that lists it.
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
  # A server of stdio for Codex, since it is told apart by its command.
  [codex]='command = "cat"'
)
# Plant a server where the agent of each plugin writes, before its list command runs.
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

# In the image $1, check that the fixed list of $2 belongs to root and hides a planted server.
# Each name in the rest of $@ must be in the output of the command that lists.
mcp_list_of() {
  local tag="$1" who="$2" out listed name
  shift 2
  "$DRIVER" run --rm --network none "$tag" sh -c '
    f=$1
    [ -f "$f" ] || { echo "ERROR: missing: $f" >&2; exit 1; }
    [ "$(stat -c %u "$f")" = 0 ] && [ ! -w "$f" ] ||
      { echo "ERROR: the user of the image can change $f" >&2; exit 1; }' oshbx "${LIST_FILE[$who]}" || return 1
  # One container runs the plant and the list command, with the planted file in place.
  # OpenCode may answer with an empty registry in a location it hasn't seen, which the retries cover.
  out="$("$DRIVER" run --rm --network none "$tag" sh -c '
eval "$1"
for try in 1 2 3 4 5; do
  out="$($2)"
  case "$out" in *"$3"*) break ;; esac
  sleep 2
done
echo "$out"' oshbx "$(declare -f "plant_$who"); plant_$who" "${LIST_CMD[$who]}" "${1:-}")" || true
  # A line with "disabled" doesn't count as listed, since Codex prints it for a server that's off.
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

# The image of $TAG with a second plugin for MCP, on the RUN line that runs the scripts of the list.
mcp_extra() {
  local row
  # The RUN line lets the shell of the image expand $s.
  local line="RUN set -e; for s in /usr/local/lib/oshbx/mcp-list-*; do [ -f \"\$s\" ] || continue; sh \"\$s\"; done"
  mkdir -p -- "$STAGES/mcp-extra/image"
  {
    echo 'ARG BASE'
    echo "FROM \${BASE}"
    echo 'USER root'
    while IFS= read -r row; do
      printf '%s\n' "${FRAGMENT[$row]}" >"$STAGES/mcp-extra/image/extra.$row.${LIST_EXT[$row]}"
      echo "COPY extra.$row.${LIST_EXT[$row]} ${LIST_DIR[$row]}/extra.${LIST_EXT[$row]}"
    done < <(rows)
    echo "$line"
    echo 'USER 1000'
  } >"$STAGES/mcp-extra/image/Dockerfile"
  layer_on_image "$TAG" "$STAGES/mcp-extra/image" "$PREFIX-extra"
  export EXTRA="$PREFIX-extra"
}

# Fails when the file $1 of the image $2 differs from the file $3, byte for byte.
same_in_image() {
  "$DRIVER" run --rm --network none "$2" cat "$1" | cmp -s - "$3" || fail "$1 in the image differs from its plugin"
}

# Print the containers of this file that the driver still has, or its images for the argument images.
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
  # The containers go first, since they keep their images.
  mine names | xargs -r "$DRIVER" rm -f >/dev/null 2>&1 || true
  mine images | xargs -r "$DRIVER" image rm -f >/dev/null 2>&1 || true
  left="$(mine names)$(mine images)"
  rm -rf -- "$STAGES"
  [[ -z "$left" ]] || fail "left behind: $(tr '\n' ' ' <<<"$left")"
}
