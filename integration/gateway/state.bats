#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'

# The cache of mise for this sandbox: the archive of the tools it installed, on the platform of the sandbox.
mise_cache() { ls "$OSHBX_STATE_DIR/$NAME.state/sandbox/.local/share/mise/"installs.*.tgz; }

# The cache of the directory $1 for this sandbox, which the conf of a plugin names.
cache_of() { ls "$OSHBX_STATE_DIR/$NAME.state$1."*.tgz; }

@test "state: a link and a 0755 file of a persisted directory come back whole after a rebuild, and a save prints the size and the time" {
  local archive="$OSHBX_STATE_DIR/$NAME.state/sandbox/first-keep.tgz" t
  in_sandbox sh -c 'mkdir -p /sandbox/first-keep/sub && echo notes >/sandbox/first-keep/notes
    printf "#!/bin/sh\necho run\n" >/sandbox/first-keep/sub/run && chmod 755 /sandbox/first-keep/sub/run
    ln -s notes /sandbox/first-keep/link'
  t=$SECONDS
  run oshbx "$REPO" pull
  assert_success
  echo "the stream through the gateway: $(du -h -- "$archive" | cut -f1) in $((SECONDS - t))s"
  assert_output --partial "==> saved $NAME:/sandbox/first-keep to $archive"
  # The archive keeps the link and the mode, where the copy through the gateway lost them.
  run tar -tzvf "$archive"
  assert_output --regexp 'rwxr-xr-x [^ ]+ +[^ ]+ +[0-9]+ .* first-keep/sub/run$'
  assert_output --regexp 'first-keep/link -> notes$'
  run oshbx "$REPO" rebuild
  assert_success
  openshell sandbox start "$NAME"
  read_target
  run in_sandbox sh -c '[ "$(readlink /sandbox/first-keep/link)" = notes ] && [ -x /sandbox/first-keep/sub/run ] &&
    [ "$(cat /sandbox/first-keep/notes)" = notes ]'
  assert_success
  # The session didn't change a file since the save, and the next pull saves nothing.
  run oshbx "$REPO" pull
  assert_success
  refute_output --partial '==> saved'
}

@test "state: a session that changes nothing saves nothing" {
  local archive="$OSHBX_STATE_DIR/$NAME.state/sandbox/first-keep.tgz" before
  in_sandbox sh -c 'mkdir -p /sandbox/first-keep && echo kept >/sandbox/first-keep/notes'
  oshbx "$REPO" pull
  assert_file_exists "$archive"
  before="$(cat -- "$archive.hash")"
  openshell sandbox start "$NAME"
  run oshbx "$REPO" once
  assert_success
  refute_output --partial '==> saved'
  assert_equal "$before" "$(cat -- "$archive.hash")"
  assert_equal kept "$(saved "$archive" first-keep/notes)"
}

@test "state: the cache of mise is saved once, and a mise install that had nothing to install changes nothing" {
  local cache hash t
  printf '[tools]\njq = "latest"\n' >"$REPO/mise.toml"
  git -C "$REPO" add -A
  git -C "$REPO" commit -qm mise
  # The push of the sandbox that exists installs the tool into the directory the mise plugin caches.
  run oshbx "$REPO" push
  assert_success
  openshell sandbox start "$NAME"
  read_target
  run in_sandbox sh -c "cd '$TARGET' && mise exec -- jq --version"
  assert_success
  t=$SECONDS
  run oshbx "$REPO" pull
  assert_success
  cache="$(mise_cache)"
  echo "the stream of the cache through the gateway: $(du -h -- "$cache" | cut -f1) in $((SECONDS - t))s"
  assert_output --partial "==> saved $NAME:/sandbox/.local/share/mise/installs to $cache"
  hash="$(cat -- "$cache.hash")"
  # The next push runs mise install again, which has nothing to install.
  run oshbx "$REPO" push
  assert_success
  run oshbx "$REPO" pull
  assert_success
  refute_output --partial '==> saved'
  assert_equal "$hash" "$(cat -- "$cache.hash")"
}

@test "state: the cache of mise makes mise install say the tools are installed already in a sandbox that replaces the first" {
  local cache
  printf '[tools]\njq = "latest"\n' >"$REPO/mise.toml"
  git -C "$REPO" add -A
  git -C "$REPO" commit -qm mise
  oshbx "$REPO" push
  oshbx "$REPO" pull
  cache="$(mise_cache)"
  assert_file_exists "$cache"
  # A sandbox that oshbx creates again starts from the working tree and the archives, as after a rebuild.
  oshbx "$REPO" discard
  sandbox_up
  run in_sandbox sh -c "cd '$TARGET' && mise install"
  assert_success
  [[ -z "$output" || "$output" =~ installed ]] ||
    fail "mise install says more than that the tools are installed: $output"
  run in_sandbox sh -c "cd '$TARGET' && mise exec -- jq --version"
  assert_success
  assert_output --regexp '^jq-[0-9]'
  run oshbx "$REPO" pull
  refute_output --partial '==> saved'
}

@test "state: the cache of uv (A replacement sandbox): the push installs, the pull saves each cache once, a push with nothing to install saves nothing, and a sandbox that replaces the first installs from the caches" {
  local first second hash
  uv_project
  git -C "$REPO" add -A
  git -C "$REPO" commit -qm uv
  # The push of the sandbox that exists makes uv manage a Python into the two directories the uv plugin caches.
  run oshbx "$REPO" push
  assert_success
  openshell sandbox start "$NAME"
  read_target
  run in_sandbox sh -c "cd '$TARGET' && .venv/bin/python --version"
  assert_success
  run oshbx "$REPO" pull
  assert_success
  first="$(cache_of /sandbox/.cache/uv)"
  second="$(cache_of /sandbox/.local/share/uv)"
  assert_output --partial "==> saved $NAME:/sandbox/.cache/uv to $first"
  assert_output --partial "==> saved $NAME:/sandbox/.local/share/uv to $second"
  assert_equal 2 "$(grep -c -F '==> saved' <<<"$output")"
  # A second install may add to the caches. A third has nothing to do and leaves them as they were.
  run oshbx "$REPO" push
  assert_success
  run oshbx "$REPO" pull
  assert_success
  hash="$(cat -- "$first.hash" "$second.hash")"
  run oshbx "$REPO" push
  assert_success
  run oshbx "$REPO" pull
  assert_success
  refute_output --partial '==> saved'
  assert_equal "$hash" "$(cat -- "$first.hash" "$second.hash")"
  # A sandbox that oshbx creates again starts from the archives. With its hosts denied, its install runs from the caches.
  printf 'network\n' | write_drop_in uv 10-no-network.conf
  oshbx "$REPO" discard
  sandbox_up
  run oshbx "$REPO" push
  assert_success
  openshell sandbox start "$NAME"
  run in_sandbox sh -c "cd '$TARGET' && .venv/bin/python --version"
  assert_success
  run oshbx "$REPO" pull
  assert_success
  refute_output --partial '==> saved'
}

@test "state: the cache of pnpm (A replacement sandbox): the push installs, the pull saves the store once, a push with nothing to install saves nothing, and a sandbox that replaces the first installs from the cache" {
  local cache hash
  pnpm_project
  git -C "$REPO" add -A
  git -C "$REPO" commit -qm pnpm
  # The push of the sandbox that exists installs the package into the store the pnpm plugin caches.
  run oshbx "$REPO" push
  assert_success
  openshell sandbox start "$NAME"
  read_target
  run in_sandbox sh -c "cd '$TARGET' && node -e 'require(\"ms\")'"
  assert_success
  run oshbx "$REPO" pull
  assert_success
  cache="$(cache_of /sandbox/.local/share/pnpm)"
  assert_output --partial "==> saved $NAME:/sandbox/.local/share/pnpm to $cache"
  assert_equal 1 "$(grep -c -F '==> saved' <<<"$output")"
  # A second install may add to the store. A third has nothing to do and leaves the cache as it was.
  run oshbx "$REPO" push
  assert_success
  run oshbx "$REPO" pull
  assert_success
  hash="$(cat -- "$cache.hash")"
  run oshbx "$REPO" push
  assert_success
  run oshbx "$REPO" pull
  assert_success
  refute_output --partial '==> saved'
  assert_equal "$hash" "$(cat -- "$cache.hash")"
  # A sandbox that oshbx creates again starts from the archives. With the registry denied, its install runs from the cache.
  printf 'network\n' | write_drop_in pnpm 10-no-registry.conf
  oshbx "$REPO" discard
  sandbox_up
  run oshbx "$REPO" push
  assert_success
  openshell sandbox start "$NAME"
  run in_sandbox sh -c "cd '$TARGET' && node -e 'require(\"ms\")'"
  assert_success
  run oshbx "$REPO" pull
  assert_success
  refute_output --partial '==> saved'
}

@test "state: the cache of npm (A replacement sandbox): the push installs, the pull saves the cache once, a push with nothing to install saves nothing, and a sandbox that replaces the first installs from the cache" {
  local cache hash
  npm_project
  git -C "$REPO" add -A
  git -C "$REPO" commit -qm npm
  run oshbx "$REPO" push
  assert_success
  openshell sandbox start "$NAME"
  read_target
  run in_sandbox sh -c "cd '$TARGET' && node -e 'require(\"ms\")'"
  assert_success
  run oshbx "$REPO" pull
  assert_success
  cache="$(cache_of /sandbox/.npm/_cacache)"
  assert_output --partial "==> saved $NAME:/sandbox/.npm/_cacache to $cache"
  assert_equal 1 "$(grep -c -F '==> saved' <<<"$output")"
  # npm ci writes node_modules again at each push. A third install has nothing to add to the cache.
  run oshbx "$REPO" push
  assert_success
  run oshbx "$REPO" pull
  assert_success
  hash="$(cat -- "$cache.hash")"
  run oshbx "$REPO" push
  assert_success
  run oshbx "$REPO" pull
  assert_success
  refute_output --partial '==> saved'
  assert_equal "$hash" "$(cat -- "$cache.hash")"
  # A sandbox that oshbx creates again starts from the archive. With the registry denied, its install runs from the cache.
  printf 'network\n' | write_drop_in npm 10-no-registry.conf
  oshbx "$REPO" discard
  sandbox_up
  run oshbx "$REPO" push
  assert_success
  openshell sandbox start "$NAME"
  run in_sandbox sh -c "cd '$TARGET' && node -e 'require(\"ms\")'"
  assert_success
  run oshbx "$REPO" pull
  assert_success
  refute_output --partial '==> saved'
}

@test "state: stop, then a session: the end of the session saves the state, and prune with the state flag removes it" {
  local state="$OSHBX_STATE_DIR/$NAME.state" i
  oshbx "$REPO" stop
  first_session
  in_sandbox sh -c 'mkdir -p /sandbox/first-keep && echo kept >/sandbox/first-keep/notes'
  in_sandbox touch go-first
  for ((i = 0; i < 90; i++)); do
    kill -0 "$FIRST_PID" 2>/dev/null || break
    sleep 1
  done
  if kill -0 "$FIRST_PID" 2>/dev/null; then
    fail "the first session didn't end"
  fi
  FIRST_PID=""
  assert_equal kept "$(saved "$state/sandbox/first-keep.tgz" first-keep/notes)"
  # The function oshbx takes the directory first, although prune needs none.
  run oshbx "$REPO" prune --state
  assert_success
  assert_output --partial "==> pruned: $NAME ($TOP)"
  assert_output --partial "==> removed the saved state of $NAME: $state"
  assert_not_exists "$state"
}
