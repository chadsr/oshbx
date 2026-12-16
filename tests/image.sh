#!/usr/bin/env bash
# Build the sandbox image chain with real Docker and smoke-test all tools and sandbox.sh without network.
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
((${#})) || set -- alpine
stages="$(mktemp -d)"
cleanup() {
  rm -rf "$stages"
  docker image ls --format '{{.Repository}}:{{.Tag}}' | grep "^oshbx-check:$$-" |
    xargs -r docker image rm -f >/dev/null || true
}
trap cleanup EXIT

stages() {
  local dir
  echo "$root/bases/$1"
  for dir in "$root"/agents/*/image "$root"/plugins/*/image; do
    [[ ! -d "$dir" ]] || echo "$dir"
  done | LC_ALL=C sort
}

sandbox_text() {
  local f
  for f in "$root"/agents/*/sandbox.sh "$root"/plugins/*/sandbox.sh; do [[ ! -f "$f" ]] || cat "$f"; done
  cat "$root/lib/oshbx/sandbox.sh"
}

build() {
  local -a arg=()
  local stage="$stages/$3"
  # As cp_follow does in the build of oshbx, the code follows a link in the layer, an agent's instructions included.
  mkdir -- "$stage" && cp -RL "$1/." "$stage/"
  [[ -z "${2:-}" ]] || arg=(--build-arg "BASE=$2")
  docker build --progress=plain "${arg[@]}" -t "$3" "$stage"
}

# A digest of one architecture puts a binary of x86_64 in an image built on a Mac, and Rosetta hides it from the builds.
while IFS= read -r ref; do
  index="$(docker buildx imagetools inspect --raw "$ref")"
  jq -e '[.manifests[]?.platform | .os == "linux" and .architecture == "arm64"] | any' <<<"$index" >/dev/null ||
    {
      echo "ERROR: $ref has no linux/arm64, which a build on a Mac needs: pin the digest of its index" >&2
      exit 1
    }
done < <(grep -ohE '[^ ="]+@sha256:[0-9a-f]{64}' "$root"/bases/*/Dockerfile "$root"/agents/*/image/Dockerfile \
  "$root"/plugins/*/image/Dockerfile | sort -u)

for base; do
  prev=
  n=0
  while IFS= read -r dir; do
    n=$((n + 1))
    tag="oshbx-check:$$-$n"
    echo "==> ${dir#"$root"/}"
    build "$dir" "$prev" "$tag"
    # oshbx removes images without -f and relies on this refusal to keep the image of a sandbox that still exists.
    docker create --name "oshbx-check-$$-$n" "$tag" true >/dev/null
    docker image rm "$tag" >/dev/null 2>&1 &&
      {
        echo "ERROR: Docker removed the image of a stopped container: oshbx relies on its refusal" >&2
        exit 1
      }
    docker rm "oshbx-check-$$-$n" >/dev/null
    [[ -z "$prev" ]] || docker image rm -f "$prev" >/dev/null
    prev=$tag
  done < <(stages "$base")
  docker run --rm --network none "$tag" sh -c '
    for d in . .config .cache .local .local/share .local/state; do
      [ -w "$HOME/$d" ] || { echo "ERROR: not writable by the user of the image: $HOME/$d" >&2; exit 1; }
    done'
  user="$(docker image inspect -f '{{.Config.User}}' "$tag")"
  [[ "$user" =~ ^[0-9]+(:[0-9]+)?$ ]] || {
    echo "ERROR: the user of the image is '${user}', not a number: set USER in the base or the last layer" >&2
    exit 1
  }
  docker run --rm --network none "$tag" sh -c '
    for d in /etc/opencode /etc/claude-code /etc/profile.d/*.sh; do
      [ -e "$d" ] || { echo "ERROR: missing: $d" >&2; exit 1; }
      [ "$(stat -c %u "$d")" = 0 ] && [ ! -w "$d" ] ||
        { echo "ERROR: the user of the image can change $d" >&2; exit 1; }
    done'
  pinned=(
    HOME=/sandbox
    DO_NOT_TRACK=1
    OPENCODE_DISABLE_AUTOUPDATE=1
    CLAUDE_CONFIG_DIR=/sandbox/.local/share/claude
    OPENSPEC_TELEMETRY=0
  )
  for shell in 'sh -c' 'bash -lc' 'bash -ic'; do
    read -r -a argv <<<"$shell"
    out="$(docker run --rm --network none "$tag" "${argv[@]}" env 2>/dev/null)" ||
      {
        echo "ERROR: a shell of the image did not start as $shell" >&2; exit 1
      }
    for pin in "${pinned[@]}"; do
      grep -qxF "$pin" <<<"$out" ||
        {
          echo "ERROR: a shell of the image started as $shell has not $pin" >&2; exit 1
        }
    done
  done
  for pin in "${pinned[@]}"; do
    got="$(docker run --rm --network none "$tag" bash -lc "${pin%%=*}=x" 2>&1)" || true
    [[ "$got" == *'readonly variable'* ]] ||
      {
        echo "ERROR: a login shell of the image lets ${pin%%=*} be overridden" >&2; exit 1
      }
  done
  for tool in git opencode claude mise openspec; do
    echo "==> $tool --version"
    docker run --rm --network none "$tag" "$tool" --version
  done
  echo "==> the sandbox side, under the sh of the image"
  for format in sha1 sha256; do
    out="$(sandbox_text | docker run --rm -i --network none "$tag" sh -c '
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
    [[ "$out" =~ $want ]] ||
      {
        echo "ERROR: the sandbox side did not run as expected under the sh of the image, for a repository in the" \
          "$format form:" >&2
        echo "$out" >&2
        exit 1
      }
  done
done
