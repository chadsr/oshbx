#!/bin/sh
# shellcheck shell=sh
# Dispatcher that runs in the sandbox. oshbx sends it as text, with $0 set to oshbx.
set -e
# Turn off checkout hooks and fsmonitor so an agent can't run code during oshbx git calls.
export GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0=/dev/null \
  GIT_CONFIG_KEY_1=core.fsmonitor GIT_CONFIG_VALUE_1=false
cmd=$1
shift

# Filter stdin paths to real subdirectories under $1, as git lists nested repos by dir alone.
dirs_among() {
  while IFS= read -r p; do
    p=${p%/}
    if [ -d "$1/$p" ] && [ ! -L "$1/$p" ]; then echo "$p"; fi
  done
}

own_repos() { git -C "$1" ls-files --cached --others --exclude-standard | dirs_among "$1"; }

gitlinks() { git -C "$1" -c core.quotePath=false ls-files --stage | grep "^160000" | cut -f2-; }

# Snapshot nested repo $1 via a temp git dir $2 and pack its objects into $3 as pull.sh does.
own_tree() (
  dir=$1 gitdir=$2 parent=$3 n=0 p="" t=""
  rm -rf -- "${gitdir:?}"
  git --git-dir="$gitdir" init -q --object-format="$format"
  g() { env -u GIT_INDEX_FILE git --git-dir="$gitdir" --work-tree="$dir" -c advice.addEmbeddedRepo=false "$@"; }
  # Read via temp file instead of a pipe so loop failures exit the shell under set -e.
  g ls-files --others --exclude-standard | dirs_among "$dir" >"$gitdir/oshbx-dirs"
  set -- .
  while IFS= read -r p; do
    [ "$p" != "" ] || continue
    set -- "$@" ":(exclude,literal)$p"
  done <"$gitdir/oshbx-dirs"
  g add -A -- "$@"
  n=0
  while IFS= read -r p; do
    [ "$p" != "" ] || continue
    t=$(own_tree "$dir/$p" "$gitdir/oshbx-own-$n" "$gitdir")
    n=$((n + 1))
    g read-tree --prefix="$p/" "$t"
  done <"$gitdir/oshbx-dirs"
  t=$(g write-tree)
  printf '%s\n' "$t" | git --git-dir="$gitdir" pack-objects -q --revs --stdout |
    git --git-dir="$parent" index-pack --stdin >/dev/null
  rm -rf -- "${gitdir:?}"
  echo "$t"
)

# Snapshot worktree $1 into a scratch index without touching the agent's index, flattening nested repos.
worktree_tree() {
  cd "$1"
  gitdir=$(git rev-parse --absolute-git-dir)
  format=$(git rev-parse --show-object-format)
  GIT_INDEX_FILE=$gitdir/oshbx-sync-index
  export GIT_INDEX_FILE
  # Orphan branches have no HEAD commit yet.
  if git rev-parse -q --verify HEAD >/dev/null 2>&1; then git read-tree HEAD; else git read-tree --empty; fi
  set -- .
  own_repos . >"$gitdir/oshbx-dirs"
  while IFS= read -r p; do
    [ "$p" != "" ] || continue
    git --literal-pathspecs update-index --force-remove -- "$p"
    set -- "$@" ":(exclude,literal)$p"
  done <"$gitdir/oshbx-dirs"
  gitlinks . >"$gitdir/oshbx-links"
  while IFS= read -r p; do
    [ "$p" != "" ] || continue
    git --literal-pathspecs update-index --force-remove -- "$p"
  done <"$gitdir/oshbx-links"
  git -c advice.addEmbeddedRepo=false add -A -- "$@"
  n=0
  while IFS= read -r p; do
    [ "$p" != "" ] || continue
    t=$(own_tree "$p" "$gitdir/oshbx-own-$n" "$gitdir")
    n=$((n + 1))
    git read-tree --prefix="$p/" "$t"
  done <"$gitdir/oshbx-dirs"
  rm -f "$gitdir/oshbx-dirs" "$gitdir/oshbx-links"
  git write-tree
}

case "$cmd" in
# Args: workdir, branch, commit or FETCH_HEAD, object format, then ignored paths to exclude.
prepare)
  t=$1
  # Clear anything but a real directory, such as a link: the push puts the tree there.
  { [ -d "$t" ] && [ ! -L "$t" ]; } || rm -rf -- "${t:?}"
  [ ! -L "$t/.git" ] || rm -rf -- "${t:?}/.git"
  if [ "$3" = FETCH_HEAD ]; then
    if [ -d "$t/.git" ]; then
      # Reinit if an old checkout used a different object format.
      have=$(git -C "$t" rev-parse --show-object-format 2>/dev/null || true)
      [ "$have" != "" ] && [ "$have" != "$4" ] && rm -rf -- "${t:?}/.git"
    fi
    [ -d "$t/.git" ] || git init -q --object-format="$4" "$t"
    git -C "$t" fetch -q --no-recurse-submodules /sandbox/.oshbx-sync/repo.bundle HEAD
  fi
  if [ "$2" = HEAD ]; then git -C "$t" checkout -q -f --detach "$3"; else git -C "$t" checkout -q -f -B "$2" "$3"; fi
  grep -qxF /.oshbx-sync-out/ "$t/.git/info/exclude" 2>/dev/null || echo /.oshbx-sync-out/ >>"$t/.git/info/exclude"
  shift 4
  for p in "$@"; do
    grep -qxF "/$p" "$t/.git/info/exclude" 2>/dev/null || echo "/$p" >>"$t/.git/info/exclude"
  done
  rm -rf "$t/.oshbx-sync-out"
  # Remove old submodule directories before plain-file upload replaces them.
  gitlinks "$t" >"$t/.git/oshbx-submodules"
  while IFS= read -r p; do
    [ "$p" != "" ] || continue
    rm -rf "${t:?}/${p:?}"
  done <"$t/.git/oshbx-submodules"
  rm -f "$t/.git/oshbx-submodules"
  git -C "$t" reset -q --hard HEAD
  git -C "$t" clean -qfd
  ;;
tree)
  t=$(worktree_tree "$1")
  # Protect the base tree from git gc without failing the push on a busy ref lock.
  git -C "$1" update-ref refs/oshbx-sync/base "$t" ||
    echo "WARNING: this push is not kept under a ref: a git gc in the checkout can make the next pull fail" >&2
  echo "$t"
  ;;
anchor)
  git -C "$1" update-ref refs/oshbx-sync/base "$2"
  ;;
unsynced)
  worktree_tree "$1"
  git -C "$1" rev-parse HEAD
  ;;
# Args: $1 workdir, $2 base tree, $3 host head, $4 host branch, $5 host object format (empty on discard).
snap)
  cd "$1"
  if [ "$5" != "" ] && [ "$(git rev-parse --show-object-format)" != "$5" ]; then
    echo "ERROR: the checkout in the sandbox is in the $(git rev-parse --show-object-format) object format and the" \
      "repository on the host in the $5 form, so its work cannot be pulled and stays in the sandbox" >&2
    exit 1
  fi
  grep -qxF /.oshbx-sync-out/ .git/info/exclude 2>/dev/null || echo /.oshbx-sync-out/ >>.git/info/exclude
  now=$(worktree_tree .)
  git update-ref refs/oshbx-sync/next "$now" ||
    echo "WARNING: this pull is not kept under a ref while it runs: a git gc in the checkout can make it fail" >&2
  # Report an orphan branch at $3 so its files return uncommitted without fast-forwarding.
  if git rev-parse -q --verify HEAD >/dev/null 2>&1; then c=$(git rev-parse HEAD); else c=$3; fi
  rm -rf .oshbx-sync-out
  mkdir .oshbx-sync-out
  echo "$now $c" >.oshbx-sync-out/.oshbx-sync-head
  [ "$now" = "$2" ] && [ "$c" = "$3" ] && exit 0
  # Suppress checkout diff drivers and textconv filters.
  git diff --no-ext-diff --no-textconv --name-status --no-renames "$2" "$now" >.oshbx-sync-out/changes
  git rev-list --objects "$now" "$2" --not "$3" | git pack-objects -q --stdout >.oshbx-sync-out/worktree.pack
  if [ "$c" != "$3" ] && ! git merge-base --is-ancestor HEAD "$3" 2>/dev/null; then
    if git merge-base --is-ancestor "$3" HEAD 2>/dev/null; then
      git bundle create .oshbx-sync-out/repo.bundle HEAD "^$3"
      # The host branch can fast-forward only while HEAD is still on it ($4).
      if [ "$(git rev-parse --abbrev-ref HEAD)" = "$4" ]; then
        echo ff >>.oshbx-sync-out/.oshbx-sync-head
      fi
    else
      git bundle create .oshbx-sync-out/repo.bundle HEAD
    fi
  fi
  ;;
marker)
  printf "%s\n" "$1" >/sandbox/.oshbx-layout
  ;;
marker-read)
  cat /sandbox/.oshbx-layout 2>/dev/null || echo none
  ;;
has-checkout)
  # A link at the path or at its .git counts as gone: it could lead out of the checkout.
  if [ -L "$1" ] || [ -L "$1/.git" ]; then
    echo no
  elif [ -d "$1/.git" ]; then
    echo yes
  else echo no; fi
  ;;
# For each directory given, print "<dir|link|gone> <file count>," one line each, in order.
persisted)
  for d; do
    if [ -L "$d" ]; then
      k="link"
    elif [ -d "$d" ]; then
      k="dir"
    else
      k="gone"
    fi
    # The host compares the count as text, and BSD wc pads it.
    echo "$k $(find "$d" -type f 2>/dev/null | wc -l | tr -d ' ')"
  done
  ;;
*)
  # Dispatch plugin commands defined in sandbox.sh fragments as oshbx_<cmd>.
  type "oshbx_$cmd" >/dev/null 2>&1 || {
    echo "unknown command: $cmd" >&2
    exit 1
  }
  "oshbx_$cmd" "$@"
  ;;
esac
