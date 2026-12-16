#!/usr/bin/env bash
# Stage the tree of the tag for nFPM.
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"

die() {
  echo "ERROR: $*" >&2
  exit 1
}

tag="$(git -C "$root" describe --tags --exact-match HEAD 2>/dev/null || true)"
[[ -z "$tag" || "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "tag '$tag' is not of the form vX.Y.Z"
[[ -z "$tag" || "$(git -C "$root" cat-file -t "refs/tags/$tag")" == tag ]] ||
  die "tag '$tag' is not annotated, so git archive leaves the version empty; make it with git tag -a"
version="${tag#v}"
rm -rf "$root/packaging/stage"
mkdir -p "$root/packaging/stage"
git -C "$root" archive HEAD | tar -x -C "$root/packaging/stage"
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  echo "version=${version:-0.0.0}" >>"$GITHUB_OUTPUT"
  # git archive dates each file with the committer time.
  echo "epoch=$(git -C "$root" log -1 --format=%ct HEAD)" >>"$GITHUB_OUTPUT"
fi
