#!/bin/sh
# shellcheck shell=sh
oshbx_uv() {
  cd "$1" || return 1
  [ -f uv.lock ] || return 0
  command -v uv >/dev/null ||
    {
      echo "the sandbox has no uv, so the dependencies of the repository are not installed" >&2; return 1
    }
  # prepare cleans what git doesn't ignore, and the pull brings back what git doesn't ignore either.
  grep -qxF /.venv .git/info/exclude 2>/dev/null || echo /.venv >>.git/info/exclude
  uv sync --locked && return 0
  echo "could not install the dependencies of the repository with uv; run 'uv sync' inside the sandbox" >&2
  return 1
}
