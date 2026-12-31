#!/bin/sh
# shellcheck shell=sh
oshbx_npm() {
  cd "$1" || return 1
  [ -f package-lock.json ] || return 0
  command -v npm >/dev/null ||
    {
      echo "the sandbox has no npm, so the dependencies of the repository are not installed" >&2; return 1
    }
  # prepare cleans what git doesn't ignore, and the pull brings back what git doesn't ignore either.
  grep -qxF /node_modules .git/info/exclude 2>/dev/null || echo /node_modules >>.git/info/exclude
  npm ci && return 0
  echo "could not install the dependencies of the repository with npm; run 'npm ci' inside the sandbox" >&2
  return 1
}
