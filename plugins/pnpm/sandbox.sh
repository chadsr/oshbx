#!/bin/sh
# shellcheck shell=sh
oshbx_pnpm() {
  cd "$1" || return 1
  [ -f pnpm-lock.yaml ] || return 0
  command -v pnpm >/dev/null ||
    {
      echo "the sandbox has no pnpm, so the dependencies of the repository are not installed" >&2; return 1
    }
  # prepare cleans what git doesn't ignore, and the pull brings back what it doesn't ignore either.
  grep -qxF /node_modules .git/info/exclude 2>/dev/null || echo /node_modules >>.git/info/exclude
  # pnpm's metadata cache goes under the store, to come back in a sandbox that replaces the first.
  pnpm install --frozen-lockfile --config.cache-dir=/sandbox/.local/share/pnpm/cache && return 0
  echo "could not install the dependencies of the repository with pnpm; run 'pnpm install' inside the sandbox" >&2
  return 1
}
