#!/usr/bin/env bash
# End-to-end test against a real OpenShell gateway and Docker using stub agents in a scratch repo.
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d)" name=""
# Leave the repo dir before moving XDG_STATE_HOME so mise shims do not choke on untrusted repo config.
cd -- "$scratch"
oshbx() { (cd -- "$1" && bash "$root/oshbx" "${@:2}"); }
# Drain stdin completely so openshell does not fail on SIGPIPE.
phase() { openshell sandbox get "$1" | awk '/Phase:/{p = $NF} END{print p}'; }
refused() {
  if "$@" >/dev/null 2>&1; then
    echo "ERROR: not refused: $*" >&2
    exit 1
  fi
}
# Wait for deleted sandbox containers to exit and release their volumes.
containers_gone() {
  local n=0
  while [[ -n "$(docker ps -aq --filter "name=$1")" ]]; do
    ((++n < 30)) || return 1
    sleep 1
  done
}
cleanup() {
  if [[ -n "$name" ]]; then
    openshell sandbox delete "$name" >/dev/null 2>&1 || true
    containers_gone "$name" || true
    docker volume ls --quiet | grep "^${name}-" | xargs -r docker volume rm >/dev/null 2>&1 || true
  fi
  [[ -z "$scratch" ]] || rm -rf -- "$scratch"
}
trap cleanup EXIT

real_cfg="${XDG_CONFIG_HOME:-$HOME/.config}/openshell"
cfg="$scratch/config/oshbx"
export XDG_CONFIG_HOME="$scratch/config" XDG_STATE_HOME="$scratch/state"
mkdir -p -- "$cfg/agents/first" "$cfg/agents/second" "$cfg/bases" "$XDG_STATE_HOME/oshbx-sync"
ln -s -- "$real_cfg" "$scratch/config/openshell"
sha256sum "$real_cfg"/profiles/*.yaml >"$XDG_STATE_HOME/oshbx-sync/profiles.sha256"
ln -s -- "$root/bases/alpine" "$cfg/bases/alpine"
printf 'agent=first\n' >"$cfg/config"
printf '# shellcheck shell=bash\noshbx_agent sh first.sh\noshbx_persist /sandbox/first-keep first-keep\n' \
  >"$cfg/agents/first/plugin.sh"
printf '# shellcheck shell=bash\noshbx_agent sh second.sh\n' >"$cfg/agents/second/plugin.sh"
mkdir -p -- "$cfg/plugins/stub"
cat >"$cfg/plugins/stub/plugin.sh" <<SH
# shellcheck shell=bash
stub_checkouts() { printf 'stub\t%s\t/sandbox/stub-store\n' '$scratch/store'; }
SH

repo="$scratch/repo"
git() { command git -c commit.gpgsign=false "$@"; }
identity() {
  git -C "$1" config user.name test
  git -C "$1" config user.email test@test
}
git init -q -b main --object-format=sha256 "$repo"
identity "$repo"
git -C "$repo" commit -q --allow-empty -m init
printf 'a\n' >"$repo/a"
printf 'ignored/\n' >"$repo/.gitignore"
mkdir "$repo/ignored"
printf 'secret\n' >"$repo/ignored/secret"
cat >"$repo/first.sh" <<'SH'
#!/bin/sh
echo first >>a
touch up-first
n=0
while [ ! -f go-first ] && [ "$n" -lt 300 ]; do sleep 0.2; n=$((n + 1)); done
[ -f go-first ]
SH
cat >"$repo/second.sh" <<'SH'
#!/bin/sh
n=0
while [ ! -f up-first ] && [ "$n" -lt 150 ]; do sleep 0.2; n=$((n + 1)); done
grep -qx first a
SH
git -C "$repo" add -A
git -C "$repo" commit -qm files
store="$scratch/store"
git init -q -b main --object-format=sha256 "$store"
identity "$store"
printf 's\n' >"$store/s"
git -C "$store" add -A
git -C "$store" commit -qm files

oshbx "$repo" rebuild
top="$(git -C "$repo" rev-parse --show-toplevel)"
name="$(basename -- "$XDG_STATE_HOME"/oshbx-sync/osb-*.env .env)"
[[ "$(oshbx "$repo" ls | awk -F'\t' -v r="$top" '$2 == r {n = $1} END{print n}')" == "$name" ]] || {
  echo "ERROR: oshbx ls does not name the sandbox ${name} of ${top}" >&2
  exit 1
}
target="$(sed -n 's/^target=//p' "$XDG_STATE_HOME/oshbx-sync/$name.env")"
oshbx "$repo" push
openshell sandbox start "$name"
openshell sandbox exec "$name" --workdir "$target" -- sh -c 'echo agent >>a && git commit -am "agent: a"'
oshbx "$repo" pull
grep -qx agent "$repo/a"
[[ "$(git -C "$repo" log -1 --format=%s)" == 'agent: a' ]]

# Verify synced checkouts are unmovable volume mounts and gitignored files stayed on the host.
openshell sandbox start "$name"
openshell sandbox exec "$name" --workdir "$target" -- sh -c 'echo probe >>probe && rm probe'
openshell sandbox exec "$name" -- test -f /sandbox/stub-store/s
for dir in "$target" /sandbox/stub-store; do
  refused openshell sandbox exec "$name" -- sh -c "mv $dir $dir-moved"
  refused openshell sandbox exec "$name" -- rmdir "$dir"
done
mkdir "$scratch/downloaded"
openshell sandbox download "$name" "$target/a" "$scratch/downloaded/"
grep -qx agent "$scratch/downloaded/a"
refused openshell sandbox exec "$name" -- test -e "$target/ignored/secret"

# Verify rebuild recreates synced checkout volumes while preserving persisted agent volumes.
created="$(docker volume inspect -f '{{.CreatedAt}}' "$name-checkout")"
kept="$(docker volume inspect -f '{{.CreatedAt}}' "$name-first-keep")"
rebuild_log="$scratch/rebuild.log"
oshbx "$repo" rebuild >"$rebuild_log" 2>&1 || {
  cat "$rebuild_log" >&2
  exit 1
}
grep -q "replacing ${name}" "$rebuild_log" || {
  cat "$rebuild_log" >&2
  echo "ERROR: the second rebuild replaced nothing" >&2
  exit 1
}
[[ "$(docker volume inspect -f '{{.CreatedAt}}' "$name-checkout")" != "$created" ]] || {
  echo "ERROR: the volume of the checkout survived the replacement" >&2
  exit 1
}
[[ "$(docker volume inspect -f '{{.CreatedAt}}' "$name-first-keep")" == "$kept" ]] || {
  echo "ERROR: the volume of the agent did not stay" >&2
  exit 1
}

# Verify two concurrent sessions share one sandbox and only the last exit stops it.
first_log="$scratch/first.log"
oshbx "$repo" first >"$first_log" 2>&1 &
first=$!
n=0
until openshell sandbox exec "$name" --workdir "$target" -- test -f up-first >/dev/null 2>&1; do
  if ((++n > 90)) || ! kill -0 "$first" 2>/dev/null; then
    cat "$first_log" >&2
    echo "ERROR: the first session made no edit" >&2
    exit 1
  fi
  sleep 1
done
second_log="$scratch/second.log"
oshbx "$repo" second >"$second_log" 2>&1 || {
  cat "$second_log" >&2
  exit 1
}
grep -q "joining the session of first on ${name}" "$second_log" || {
  cat "$second_log" >&2
  exit 1
}
kill -0 "$first"
[[ "$(phase "$name")" == Ready ]]
openshell sandbox exec "$name" --workdir "$target" -- touch go-first
wait "$first" || {
  cat "$first_log" >&2
  exit 1
}
[[ "$(phase "$name")" == Stopped ]]
grep -qx first "$repo/a"

# Verify discard removes synced volumes of a deleted sandbox while leaving persisted agent volumes.
openshell sandbox delete "$name" >/dev/null
containers_gone "$name" || {
  echo "ERROR: the sandbox ${name} is still there" >&2
  exit 1
}
if openshell sandbox get "$name" >/dev/null 2>&1; then
  echo "ERROR: the gateway still knows the sandbox ${name}" >&2
  exit 1
fi
oshbx "$repo" discard
volumes="$(docker volume ls --quiet | grep "^${name}-" || true)"
if [[ "$volumes" != "$name-first-keep" ]]; then
  echo "ERROR: a volume of what was synced is left, or the one of the agent is gone:" >&2
  printf '%s\n' "$volumes" >&2
  exit 1
fi
docker volume rm "$name-first-keep" >/dev/null
rm -rf -- "$scratch"
scratch="" name=""
echo "real sandbox: ok"
