# shellcheck shell=bash

pull_fail() {
  printf '%s\n' "ERROR: cannot read the changes in ${SANDBOX_NAME}:${TARGET} (step: $1); nothing was pulled from it." \
    "  'oshbx discard ${TOP}' saves what the sandbox holds under a ref, if its checkout can still be read" >&2
  return 1
}

# Download the output of snap into $out, and parse $now, $c and $ff.
# Return 1 when the download fails, 2 on a file that isn't plain and 3 on a bad head.
fetch() {
  out="$WORK/out"
  rm -rf -- "$out"
  down "$TARGET/.oshbx-sync-out" "$out" || return 1
  sx -- rm -rf -- "$TARGET/.oshbx-sync-out" || return 1
  # Don't trust the sandbox output directory. Reject its symlinks and special files.
  [[ -z "$(find "$out" ! -type d ! -type f -print -quit)" ]] || return 2
  { read -r now c && read -r ff || true; } <"$out/.oshbx-sync-head" || return 3
  is_id "$now" && is_id "$c" || return 3
}

# Snapshot the working tree in a scratch index and leave the real index alone. Nested repos are flattened.
snap_tree() (
  local link tree gitdir
  local -a repos=() excl=()
  gitdir="$(git rev-parse --absolute-git-dir)" || return 1
  GIT_INDEX_FILE="$WORK/snap" git read-tree HEAD || return 1
  mapfile -d '' -t repos < <(git ls-files -z --cached --others --exclude-standard | own_repos .)
  for link in "${repos[@]}"; do excl+=(":(exclude,literal)$link"); done
  # Remove the gitlinks first, because git add skips the paths below them.
  for link in "${repos[@]}"; do
    GIT_INDEX_FILE="$WORK/snap" git --literal-pathspecs update-index --force-remove -- "$link" || return 1
  done
  while IFS= read -r -d '' link; do
    GIT_INDEX_FILE="$WORK/snap" git --literal-pathspecs update-index --force-remove -- "$link" || return 1
  done < <(GIT_INDEX_FILE="$WORK/snap" git ls-files -s -z | paths_from 160000)
  GIT_INDEX_FILE="$WORK/snap" git -c core.autocrlf=false -c advice.addEmbeddedRepo=false add -A -- . "${excl[@]}" ||
    return 1
  for link in "${repos[@]}"; do
    tree="$(own_tree "$link" 0 "$gitdir")" || return 1
    GIT_INDEX_FILE="$WORK/snap" git read-tree --prefix="$link/" "$tree" || return 1
  done
  GIT_INDEX_FILE="$WORK/snap" git write-tree
)

# Snapshot the nested repo $1 and pack its objects into $3, as sandbox.sh does.
own_tree() (
  local dir=$1 gitdir="$WORK/own-$2" parent=$3 n=0 link tree
  local -a repos=() excl=()
  rm -rf -- "${gitdir:?}"
  git --git-dir="$gitdir" init -q --object-format="$(git rev-parse --show-object-format)" || return 1
  own() { git --git-dir="$gitdir" --work-tree="$dir" -c core.autocrlf=false -c advice.addEmbeddedRepo=false "$@"; }
  mapfile -d '' -t repos < <(own ls-files -z --others --exclude-standard | own_repos "$dir")
  for link in "${repos[@]}"; do excl+=(":(exclude,literal)$link"); done
  own add -A -- . "${excl[@]}" || return 1
  for link in "${repos[@]}"; do
    tree="$(own_tree "$dir/$link" $((n + 1)) "$gitdir")" || return 1
    n=$((n + 1))
    own read-tree --prefix="$link/" "$tree" || return 1
  done
  tree="$(own write-tree)" || return 1
  printf '%s\n' "$tree" | git --git-dir="$gitdir" pack-objects -q --revs --stdout |
    git --git-dir="$parent" index-pack --stdin >/dev/null || return 1
  rm -rf -- "${gitdir:?}"
  printf '%s\n' "$tree"
)

# Print the NUL-separated records of stdin that start with the word $1.
records_from() {
  local -a recs=() hits=()
  local rec
  mapfile -d '' -t recs
  for rec in "${recs[@]}"; do [[ "$rec" != "$1 "* ]] || hits+=("$rec"); done
  ((${#hits[@]})) || return 0
  printf '%s\0' "${hits[@]}"
}

# For each NUL-separated record of stdin that starts with the word $1, print the path after its tab.
paths_from() {
  local -a recs=() hits=()
  local rec
  mapfile -d '' -t recs
  for rec in "${recs[@]}"; do [[ "$rec" != "$1 "* ]] || hits+=("${rec#*$'\t'}"); done
  ((${#hits[@]})) || return 0
  printf '%s\0' "${hits[@]}"
}

# Print "mode object\tpath" records for tree $1. Don't use the format flag of ls-tree, which quotes tabs.
entries() {
  local -a recs=() hits=()
  local rec
  mapfile -d '' -t recs < <(git -C "${2:-.}" ls-tree -r -z "$1")
  for rec in "${recs[@]}"; do hits+=("${rec%% *} ${rec#* * }"); done
  ((${#hits[@]})) || return 0
  printf '%s\0' "${hits[@]}"
}

head_entries() {
  local tree=$1 dir="${2:-.}" rec e path link sha
  entries "$tree" "$dir"
  while IFS= read -r -d '' rec; do
    link="${rec#*$'\t'}"
    sha="${rec%%$'\t'*}"
    [[ -e "$dir/$link/.git" ]] || continue
    while IFS=$'\t' read -r -d '' e path; do printf '%s\t%s/%s\0' "$e" "$link" "$path"; done \
      < <(head_entries "${sha#160000 }" "$dir/$link" 2>/dev/null)
  done < <(entries "$tree" "$dir" | records_from 160000)
}

tracked_paths() {
  local dir="${1:-.}" link p
  git -C "$dir" ls-files -z
  while IFS= read -r -d '' link; do
    [[ ! -e "$dir/$link/.git" ]] ||
      while IFS= read -r -d '' p; do printf '%s/%s\0' "$link" "$p"; done < <(tracked_paths "$dir/$link")
  done < <(git -C "$dir" ls-files -s -z | paths_from 160000)
}

filtered_paths() {
  local path value
  while IFS= read -r -d '' path; do
    IFS= read -r -d '' _
    IFS= read -r -d '' value
    [[ "$value" == unspecified || "$value" == unset ]] || printf '%s\0' "$path"
  done < <(git check-attr --stdin -z filter)
}

# List the paths that were added from $1 to $2 and that git ignores here, outside nested repos.
ignored_additions() {
  local path
  while IFS= read -r -d '' path; do
    repo_above "$path" >/dev/null || printf '%s\0' "$path"
  done < <(git diff --name-only -z --no-renames --diff-filter=A "$1" "$2") | git check-ignore -z --stdin || true
}

# Make a three-way merge of $2 and $3 on base $1 into $WORK/merge and $WORK/messages.
# Return 1 on conflicts and 2 on error.
merge_tree() {
  local ours=$2 theirs=$3 c rc=0
  local -a opt=()
  [[ "$(git merge-tree -h 2>&1)" == *--write-tree* ]] ||
    {
      echo "ERROR: oshbx pull needs git ${GIT_MIN} or newer (git merge-tree --write-tree)" >&2; return 2
    }
  if [[ "$(git merge-tree -h 2>&1)" == *"merge-base <tree-ish>"* ]]; then
    opt=("--merge-base=$1")
  else
    # Git 2.38 and 2.39 lack the merge-base flag. Replace it with temporary commits.
    c=$(git -c user.name=oshbx -c user.email=oshbx@invalid commit-tree "$1") &&
      ours=$(git -c user.name=oshbx -c user.email=oshbx@invalid commit-tree "$ours" -p "$c") &&
      theirs=$(git -c user.name=oshbx -c user.email=oshbx@invalid commit-tree "$theirs" -p "$c") || return 2
  fi
  git merge-tree -z --no-messages --write-tree "${opt[@]}" "$ours" "$theirs" >"$WORK/merge" 2>"$WORK/merge.err" ||
    rc=$?
  ((rc == 0 || rc == 1)) || {
    clean <"$WORK/merge.err" >&2
    return 2
  }
  # Use the C locale, so that a non-UTF-8 path never makes grep treat the output as binary.
  git merge-tree --write-tree "${opt[@]}" "$ours" "$theirs" 2>/dev/null | sed -n '/^$/,$p' |
    LC_ALL=C grep -v '^Auto-merging' | clean >"$WORK/messages" || true
  return "$rc"
}

# Set BACK[path] to kept, filtered or undone for each path where the pull must keep the host version.
undone() {
  local base=$1 now=$2 path b h o n bm bo hm ho om oo nm no
  local -a changed=()
  local -A moved=() idx=()
  BACK=()
  # Track renames, so that a path that the sandbox moved doesn't count as a deletion to undo.
  while IFS= read -r -d '' n; do
    [[ "$n" == [RC]* ]] || continue
    IFS= read -r -d '' path
    moved["$path"]=x
    IFS= read -r -d '' n
    RENAMED["$n"]="$path"
  done < <(git diff -z --name-status --diff-filter=RC -M "$base" "$now")
  while IFS= read -r -d '' path; do idx["$path"]=x; done < <(tracked_paths)
  FILTERED=()
  mapfile -d '' -t changed < <(git diff --name-only -z --no-renames "$base" "$now")
  ((${#changed[@]})) || return 0
  while IFS= read -r -d '' path; do FILTERED["$path"]=x; done < <(filtered_paths < <(printf '%s\0' "${changed[@]}"))
  for path in "${changed[@]}"; do
    b="${E_B[$path]-}" h="${E_H[$path]-}" o="${E_O[$path]-}" n="${E_N[$path]-}"
    bm="${b%% *}" bo="${b#* }" hm="${h%% *}" ho="${h#* }" om="${o%% *}" oo="${o#* }" nm="${n%% *}" no="${n#* }"
    if [[ ("${path##*/}" == .gitignore || "${path##*/}" == .gitattributes) && "$o" != "$n" ]] &&
      ! repo_above "$path" >/dev/null; then
      BACK["$path"]=kept
    elif [[ -z "$n" ]]; then
      # The sandbox deleted a path with uncommitted host work.
      [[ -n "$b" && -n "$o" && -z "${moved[$path]-}" ]] || continue
      if [[ -z "$h" || -z "${idx[$path]-}" ]] || [[ "$bm" != "$hm" && "$om" != "$hm" ]] ||
        [[ "$bo" != "$ho" && "$oo" != "$ho" ]]; then BACK["$path"]=undone; fi
    elif [[ -n "$b" && -n "${FILTERED[$path]-}" ]] && ! repo_above "$path" >/dev/null; then
      # Keep the host version, because the sandbox lacks the clean filter.
      BACK["$path"]=filtered
    elif [[ -n "${b}${h}" ]]; then
      # The sandbox reverted the work of the host that wasn't committed.
      if [[ "$bm" != "$hm" && "$om" != "$hm" && "$nm" == "$hm" ]] ||
        [[ "$bo" != "$ho" && "$oo" != "$ho" && "$no" == "$ho" ]]; then BACK["$path"]=undone; fi
    fi
  done
}

# Write index-info records for the conflicts and the BACK entries to $1, and skip the paths in $2.
write_stages() {
  local -n skip=$2
  local rec path last="" e
  local -A seen=()
  {
    while IFS= read -r -d '' rec; do
      [[ "$rec" == *$'\t'* ]] || continue
      path="${rec#*$'\t'}"
      [[ -z "${skip[$path]-}" ]] || continue
      [[ "$path" == "$last" ]] || {
        printf '0 %s\t%s\0' "$ZERO" "$path"
        last="$path"
      }
      printf '%s\0' "$rec"
      seen["$path"]=x
    done <"$WORK/merge"
    for path in "${!BACK[@]}"; do
      [[ -z "${seen[$path]-}" && -z "${skip[$path]-}" ]] || continue
      printf '0 %s\t%s\0' "$ZERO" "$path"
      for e in "${E_B[$path]:-} 1" "${E_O[$path]:-} 2" "${E_N[$path]:-} 3"; do
        [[ "$e" != " "* ]] || continue
        printf '%s\t%s\0' "$e" "$path"
      done
      seen["$path"]=x
    done
  } >"$1"
}

set_entry() {
  if [[ -n "$3" ]]; then
    GIT_INDEX_FILE="$WORK/$1" git update-index --add --cacheinfo "${3// /,},$2"
  else
    GIT_INDEX_FILE="$WORK/$1" git --literal-pathspecs update-index --force-remove -- "$2"
  fi
}

link_above() {
  local dir=$1
  while [[ "$dir" == */* ]]; do
    dir="${dir%/*}"
    [[ ! -L "$dir" ]] || {
      echo "$dir"
      return 0
    }
  done
  return 1
}

repo_dirs() {
  local p
  REPO_DIRS=()
  while IFS= read -r -d '' p; do
    [[ "$p" == "" ]] || REPO_DIRS["$p"]=x
  done < <(
    git ls-files -s -z | paths_from 160000
    git ls-files -z --cached --others --exclude-standard | own_repos .
  )
}

repo_above() {
  local dir=$1
  while [[ "$dir" == */* ]]; do
    dir="${dir%/*}"
    [[ -z "${REPO_DIRS[$dir]-}" ]] || {
      printf '%s\n' "$dir"
      return 0
    }
  done
  return 1
}

as_before() {
  if [[ -L "$1" || -L "$2" ]]; then
    [[ -L "$1" && -L "$2" ]] && [[ "$(readlink -- "$1")" == "$(readlink -- "$2")" ]]
  elif [[ -d "$1" ]]; then
    diff -r -- "$1" "$2" >/dev/null 2>&1
  else
    cmp -s -- "$1" "$2"
  fi
}

# List the unresolved conflicts in OPEN. Set PULLING when an interruption stopped the last pull.
conflicts_pending() {
  local rec path after="" final recorded
  local -A A=() F=() unmerged=()
  local -a all=() left=()
  OPEN=()
  PULLING=""
  [[ -f "$CONFLICTS" ]] || return 1
  if [[ "$(head -n 1 "$CONFLICTS")" == pulling=1 ]]; then
    PULLING=x
    return 1
  fi
  recorded="$(sed -n 's/^r=//p' "$CONFLICTS")"
  mapfile -d '' -t all < <(tail -n +3 "$CONFLICTS")
  while IFS= read -r -d '' rec; do unmerged["${rec#*$'\t'}"]=x; done < <(git ls-files -u -z)
  for path in "${all[@]:0:recorded}"; do
    [[ -n "${unmerged[$path]-}" ]] && left+=("$path")
  done
  if ((${#all[@]} > recorded)); then
    final="$(sed -n 's/^final=//p' "$CONFLICTS")"
    if [[ -n "$final" ]]; then
      while IFS= read -r -d '' rec; do F["${rec#*$'\t'}"]="${rec%%$'\t'*}"; done < <(entries "$final")
    fi
    after="$(snap_tree)" || left=("${left[@]}" "${all[@]:recorded}")
    if [[ -n "$after" ]]; then
      while IFS= read -r -d '' rec; do A["${rec#*$'\t'}"]="${rec%%$'\t'*}"; done < <(entries "$after")
      for path in "${all[@]:recorded}"; do
        [[ -n "${A[$path]-}" && "${A[$path]}" == "${F[$path]-}" ]] && left+=("$path")
      done
    fi
  fi
  ((${#left[@]})) || {
    rm -f -- "$CONFLICTS"
    return 1
  }
  OPEN=("${left[@]}")
}

# Print the arguments quoted for the shell, separated by spaces.
quoted() {
  local q
  printf -v q '%q ' "$@"
  printf '%s' "${q% }"
}

# Print the commands that resolve the paths $@, and print a command only when it applies.
resolve_hint() {
  local path rec s recorded
  local ref="refs/oshbx-sync/${SANDBOX_NAME}"
  local -a paths=("$@") all=() keep=() take=() host_gone=() sandbox_gone=() unindexed=() own=()
  local -A stages=() late=()
  while IFS= read -r -d '' rec; do
    s="${rec%%$'\t'*}"
    stages["${rec#*$'\t'}"]+=" ${s##* }"
  done < <(git ls-files -u -z)
  # A merge of the user also leaves paths unmerged. Trust the conflicts file alone.
  recorded="$(sed -n 's/^r=//p' "$CONFLICTS")"
  mapfile -d '' -t all < <(tail -n +3 "$CONFLICTS")
  for path in "${all[@]:recorded}"; do late["$path"]=x; done
  repo_dirs
  for path in "${paths[@]}"; do
    s="${stages[$path]-}"
    if [[ -z "$s" || -n "${late[$path]-}" ]]; then
      if repo_above "$path" >/dev/null; then own+=("$path"); else unindexed+=("$path"); fi
    else
      # Stage 2 holds the host version and stage 3 the sandbox version. A missing stage means that side deleted it.
      if [[ "$s" == *" 2"* ]]; then keep+=("$path"); else host_gone+=("$path"); fi
      if [[ "$s" == *" 3"* ]]; then take+=("$path"); else sandbox_gone+=("$path"); fi
    fi
  done
  {
    if ((${#keep[@]})); then
      echo "  keep yours:         git checkout --ours -- $(quoted "${keep[@]}")" \
        "&& git reset -q -- $(quoted "${keep[@]}")"
    fi
    if ((${#take[@]})); then
      echo "  take the sandbox's: git checkout --theirs -- $(quoted "${take[@]}")" \
        "&& git add -- $(quoted "${take[@]}")"
    fi
    ((${#host_gone[@]})) && echo "  keep yours, when yours deleted it: git rm -- $(quoted "${host_gone[@]}")"
    ((${#sandbox_gone[@]})) && echo "  take the sandbox's, when it deleted the file:" \
      "git rm -- $(quoted "${sandbox_gone[@]}")"
    if ((${#unindexed[@]})); then
      echo "  not in the index, so git status does not list it as a conflict: edit it, or take a side with"
      echo "    keep yours:         git restore --source=$ref.host --worktree -- $(quoted "${unindexed[@]}")"
      echo "    take the sandbox's: git restore --source=$ref.sandbox --worktree -- $(quoted "${unindexed[@]}")"
    fi
    if ((${#own[@]})); then
      echo "  inside a repository of its own, so no index here holds it: edit the file, or take a side with"
      for path in "${own[@]}"; do
        echo "    keep yours:         git show $ref.host:$(quoted "$path") > $(quoted "$path")"
        echo "    take the sandbox's: git show $ref.sandbox:$(quoted "$path") > $(quoted "$path")"
      done
    fi
    echo "  then run 'oshbx pull' again. Yours as it was before the pull: $ref.host; the sandbox's: $ref.sandbox;" \
      "what the merge wrote: $ref.merged"
  } | clean >&2
}

index_free() {
  local s
  for s in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD REBASE_HEAD; do
    git rev-parse -q --verify "$s" >/dev/null 2>&1 && return 1
  done
  [[ -z "$(git ls-files -u)" ]]
}

# Return 0 when a path has staged and unstaged changes, which a mixed reset would lose.
half_staged() {
  local st
  st="$(git status --porcelain=v1)" || return 0
  grep -qE '^[MADRCTU][MDTU] ' <<<"$st"
}

pull_refused() {
  rm -f -- "$CONFLICTS"
  echo "ERROR: nothing was applied: $*. The state is unchanged and the pull is offered again" | clean >&2
  return 1
}

# Pull the tree, then save the persisted directories when this pull started the sandbox.
pull() {
  local rc=0
  pull_tree "$@" || rc=$?
  if [[ -z "${NO_STATE_SAVE:-}" && -n "${PULL_STARTED:-}" ]] && ! others_run && ! state_save; then
    # shellcheck disable=SC2034  # read by reconcile in lib/oshbx/lifecycle.sh
    STATE_SAVE_FAILED=1
  fi
  return "$rc"
}

pull_tree() {
  local base head0 branch0 have now="" c ff="" out="" tip ref parked rc=0 host="" cur="" prev="" merged final goal
  local from after err pending=0 late="" kept=""
  local off="" traps path rec e link repo free="" bad="" half=0 p want
  local -a paths=() open=() lost=() wrong=() left=() changed=() left_dirs=()
  local -A E_B=() E_H=() E_O=() E_N=() E_A=() E_F=() E_C=() E_P=() E_R=() BACK=() SKIP=() IDX=() HENT=() CONF=()
  local -A E_T=() IGNORED=() E_M=() RENAMED=() SPARSE=() FILTERED=() REPO_DIRS=() DELETED=()
  local -A EDITED=()
  ZERO=0000000000000000000000000000000000000000000000000000000000000000
  [[ "$(git rev-parse --show-object-format)" == sha256 ]] || ZERO=${ZERO:0:40}
  if [[ ! -f "$STATE" ]]; then
    rc=0
    unknown_or_gone "pulled from it" || rc=$?
    ((rc != 2)) && return 1
    log "nothing to pull (no state file for ${SANDBOX_NAME})"
    return
  fi
  if [[ -z "$(state base_tree)" ]]; then
    log "nothing to pull (nothing was pushed into ${SANDBOX_NAME})"
    return
  fi
  work_dir
  if conflicts_pending; then
    echo "ERROR: nothing was pulled: ${#OPEN[@]} to resolve from the last pull of ${SANDBOX_NAME} (git" \
      "status shows them):" >&2
    printf '  %s\n' "${OPEN[@]}" | clean >&2
    resolve_hint "${OPEN[@]}"
    return 1
  fi
  start_sandbox || rc=$?
  if ((rc == 2)); then
    gone sandbox
    return
  fi
  if ((rc != 0)); then
    pull_fail start
    return
  fi
  PULL_STARTED=1
  have="$(rsh has-checkout "$TARGET" 2>/dev/null)" || true
  case "$have" in
  yes) ;;
  no)
    gone checkout
    return
    ;;
  *)
    pull_fail has-checkout
    return
    ;;
  esac
  base="$(state base_tree)"
  is_id "$base" || {
    echo "ERROR: the state file of ${SANDBOX_NAME} holds no tree id (base_tree), so nothing was pulled." \
      "'oshbx discard ${TOP}' saves what the sandbox holds under a ref" >&2
    return 1
  }
  head0="$(state host_head)"
  branch0="$(state branch)"
  # Check each step by hand, because set -e doesn't apply when pull runs under if or ||.
  rsh snap "$TARGET" "$base" "$head0" "$branch0" "$(git rev-parse --show-object-format)" || pull_fail snap || return
  fetch || rc=$?
  case $rc in
  1) pull_fail download || return ;;
  2) pull_fail "not plain files in .oshbx-sync-out" || return ;;
  3) pull_fail head || return ;;
  esac
  if [[ "$now" == "$base" && "$c" == "$head0" ]]; then
    log "nothing to pull"
    [[ -z "$PULLING" ]] || rm -f -- "$CONFLICTS"
    return
  fi
  [[ "$(git merge-tree -h 2>&1)" == *--write-tree* ]] ||
    {
      echo "ERROR: oshbx pull needs git ${GIT_MIN} or newer (git merge-tree --write-tree); nothing was pulled" >&2
      return 1
    }
  [[ -f "$out/worktree.pack" ]] || pull_fail pack || return
  git index-pack --stdin <"$out/worktree.pack" >/dev/null 2>"$WORK/err" || {
    clean <"$WORK/err" >&2
    pull_fail pack || return
  }
  { git cat-file -e "$now^{tree}" && git cat-file -e "$base^{tree}"; } 2>/dev/null || pull_fail trees || return
  tip="$c"
  ref=""
  if [[ -f "$out/repo.bundle" ]]; then
    git fetch -q "$out/repo.bundle" HEAD 2>>"$WORK/err" || {
      clean <"$WORK/err" >&2
      pull_fail fetch || return
    }
    [[ ! -s "$WORK/err" ]] || clean <"$WORK/err" >&2
    # Read FETCH_HEAD instead of the bundle header list, which the sandbox controls.
    tip="$(git rev-parse FETCH_HEAD)" || pull_fail head || return
    # The ref gets a suffix when the new tip doesn't include the commits that an earlier pull parked there.
    ref="refs/oshbx-sync/$SANDBOX_NAME"
    if parked="$(git rev-parse -q --verify "$ref" 2>/dev/null)" &&
      ! git merge-base --is-ancestor "$parked" "$tip" 2>/dev/null; then
      ref+="-${tip:0:7}"
    fi
  fi
  git merge-base --is-ancestor "$head0" "$tip" 2>/dev/null || off=x
  if [[ -n "$off" && -z "${FORCE:-}" ]]; then
    echo "ERROR: nothing was applied: the sandbox is at ${tip:0:7}, not on top of ${head0:0:7} (a reset, a checkout" \
      "or an amended commit there)" >&2
    echo "  'oshbx pull --force ${TOP}' applies its tree with the same protection and keeps its commits in" \
      "refs/oshbx-sync/${SANDBOX_NAME}; 'oshbx discard ${TOP}' drops its work" >&2
    return 1
  fi
  cur="$(snap_tree)" || {
    echo "ERROR: cannot read the working tree as git sees it (git add failed on a file it cannot read?); nothing" \
      "was applied" >&2
    return 1
  }
  # Check this before the apply, because a file that was edited during the pull would look half-staged.
  half_staged && half=1
  host="$cur"
  if [[ -n "$PULLING" ]]; then
    host="$(git rev-parse -q --verify "refs/oshbx-sync/$SANDBOX_NAME.host" 2>/dev/null)" || host=""
    if ! { is_id "$host" && git cat-file -e "$host^{tree}" 2>/dev/null; }; then
      echo "WARNING: the interrupted pull left no tree to go on from; merging on the working tree as it is now" >&2
      host="$cur"
    fi
  fi
  git update-ref --create-reflog "refs/oshbx-sync/$SANDBOX_NAME.host" "$host" &&
    git update-ref --create-reflog "refs/oshbx-sync/$SANDBOX_NAME.sandbox" "$now" || pull_fail refs || return
  printf 'pulling=1\n' >"$CONFLICTS"
  # Make sure the state file can be written before the working tree changes.
  save_state "$branch0" "$head0" "$base" || {
    rm -f -- "$CONFLICTS"
    echo "ERROR: cannot write the state file ${STATE}: nothing was pulled, the work is still in ${SANDBOX_NAME}" >&2
    return 1
  }
  log "pull from ${SANDBOX_NAME}:${TARGET}"
  clean <"$out/changes" | sed 's/^/  /'
  if [[ -n "$off" ]]; then
    echo "  applied as asked (--force): the sandbox is at ${tip:0:7}, not on top of ${head0:0:7}"
  fi
  if [[ -n "$ref" ]]; then git update-ref "$ref" "$tip" || pull_fail "park ${ref#refs/}" || return; fi
  merge_tree "$base" "$host" "$now"
  rc=$?
  if ((rc == 2)); then
    rm -f -- "$CONFLICTS"
    echo "ERROR: git could not merge the sandbox's tree onto yours: nothing was applied and the pull is offered" \
      "again" >&2
    return 1
  fi
  IFS= read -r -d '' merged <"$WORK/merge" || merged=""
  is_id "$merged" || {
    rm -f -- "$CONFLICTS"
    echo "ERROR: git merge-tree printed no tree; nothing was applied and the pull is offered again" >&2
    return 1
  }
  while IFS= read -r -d '' rec; do E_B["${rec#*$'\t'}"]="${rec%%$'\t'*}"; done < <(entries "$base")
  while IFS= read -r -d '' rec; do E_H["${rec#*$'\t'}"]="${rec%%$'\t'*}"; done < <(head_entries "${head0}^{tree}")
  repo_dirs
  while IFS= read -r -d '' rec; do E_O["${rec#*$'\t'}"]="${rec%%$'\t'*}"; done < <(entries "$host")
  while IFS= read -r -d '' rec; do E_N["${rec#*$'\t'}"]="${rec%%$'\t'*}"; done < <(entries "$now")
  undone "$base" "$now"
  final="$merged"
  if ((${#BACK[@]})); then
    GIT_INDEX_FILE="$WORK/final" git read-tree "$merged" || bad=x
    for path in "${!BACK[@]}"; do
      set_entry final "$path" "${E_O[$path]-}" || bad=x
    done
    final="$(GIT_INDEX_FILE="$WORK/final" git write-tree)" || bad=x
    [[ -z "$bad" ]] || {
      rm -f -- "$CONFLICTS"
      echo "ERROR: cannot build the tree to apply; nothing was applied and the pull is offered again" >&2
      # Print the reason: a kept host path clashes with a file or a directory of the merged tree.
      while IFS= read -r -d '' rec; do E_M["${rec#*$'\t'}"]="${rec%%$'\t'*}"; done < <(entries "$merged")
      for path in "${!BACK[@]}"; do
        p="$path"
        while [[ "$p" == */* ]]; do
          p="${p%/*}"
          [[ -z "${E_M[$p]-}" ]] || echo "  ${path}, kept here, is inside ${p}, which the sandbox made a file"
        done
        for p in "${!E_M[@]}"; do
          [[ "$p" != "$path/"* ]] || echo "  ${path}, kept here, is a file where the sandbox made a directory"
        done
      done | clean >&2
      return 1
    }
  fi
  while IFS= read -r -d '' rec; do E_F["${rec#*$'\t'}"]="${rec%%$'\t'*}"; done < <(entries "$final")
  prev=""
  if [[ -n "$PULLING" ]]; then
    prev="$(git rev-parse -q --verify "refs/oshbx-sync/$SANDBOX_NAME.merged" 2>/dev/null)" &&
      git cat-file -e "$prev^{tree}" 2>/dev/null || prev=""
  fi
  git update-ref --create-reflog "refs/oshbx-sync/$SANDBOX_NAME.merged" "$final" || pull_fail refs || return
  # When resuming, apply only the paths that the interrupted pull didn't write.
  from="$host"
  goal="$final"
  if [[ "$host" != "$cur" ]]; then
    while IFS= read -r -d '' rec; do E_C["${rec#*$'\t'}"]="${rec%%$'\t'*}"; done < <(entries "$cur")
    if [[ -n "$prev" ]]; then
      while IFS= read -r -d '' rec; do E_P["${rec#*$'\t'}"]="${rec%%$'\t'*}"; done < <(entries "$prev")
      GIT_INDEX_FILE="$WORK/from" git read-tree "$host" || bad=x
      mapfile -d '' -t changed < <(git diff --name-only -z --no-renames "$host" "$prev")
      # Remove the deleted entries first, so that a path can change between file and directory.
      for path in "${changed[@]}"; do
        [[ "${E_C[$path]-}" == "${E_P[$path]-}" && -z "${E_P[$path]-}" ]] || continue
        set_entry from "$path" "" || bad=x
      done
      for path in "${changed[@]}"; do
        [[ "${E_C[$path]-}" == "${E_P[$path]-}" && -n "${E_P[$path]-}" ]] || continue
        set_entry from "$path" "${E_P[$path]}" || bad=x
      done
      from="$(GIT_INDEX_FILE="$WORK/from" git write-tree)" || bad=x
      [[ -z "$bad" ]] || {
        rm -f -- "$CONFLICTS"
        echo "ERROR: cannot build the tree to apply from; nothing was applied and the pull is offered again" >&2
        return 1
      }
    fi
  fi
  while IFS= read -r -d '' rec; do E_R["${rec#*$'\t'}"]="${rec%%$'\t'*}"; done < <(entries "$from")
  if [[ "$host" != "$cur" ]]; then
    GIT_INDEX_FILE="$WORK/goal" git read-tree "$from" || bad=x
    mapfile -d '' -t changed < <(git diff --name-only -z --no-renames "$from" "$final")
    for path in "${changed[@]}"; do
      [[ "${E_C[$path]-}" != "${E_F[$path]-}" && -z "${E_F[$path]-}" ]] || continue
      [[ "${E_C[$path]-}" == "${E_R[$path]-}" ]] || EDITED["$path"]=x
      set_entry goal "$path" "" || bad=x
    done
    for path in "${changed[@]}"; do
      [[ "${E_C[$path]-}" != "${E_F[$path]-}" && -n "${E_F[$path]-}" ]] || continue
      [[ "${E_C[$path]-}" == "${E_R[$path]-}" ]] || EDITED["$path"]=x
      set_entry goal "$path" "${E_F[$path]}" || bad=x
    done
    goal="$(GIT_INDEX_FILE="$WORK/goal" git write-tree)" || bad=x
    [[ -z "$bad" ]] || {
      rm -f -- "$CONFLICTS"
      echo "ERROR: cannot build the tree to apply; nothing was applied and the pull is offered again" >&2
      return 1
    }
  fi
  # Leave out ignored additions that aren't committed. The committed ones arrive later, and oshbx checks them then.
  while IFS= read -r -d '' rec; do E_T["${rec#*$'\t'}"]="${rec%%$'\t'*}"; done < <(entries "${c}^{tree}")
  GIT_INDEX_FILE="$WORK/goal" git read-tree "$goal" || bad=x
  while IFS= read -r -d '' path; do
    if [[ -n "${E_T[$path]-}" ]]; then
      IGNORED["$path"]=x
    else
      # A rename onto an ignored path would lose the merged host edits.
      [[ -z "${RENAMED[$path]-}" ]] || {
        rm -f -- "$CONFLICTS"
        {
          echo "ERROR: nothing was applied: the sandbox moved ${RENAMED[$path]} to ${path}, which is ignored here, so" \
            "the pull would drop your ${RENAMED[$path]}."
          echo "  Commit ${RENAMED[$path]} in the sandbox, or stop ignoring ${path} here, then pull again"
          echo "  'oshbx discard ${TOP}' saves what the sandbox holds under a ref"
        } | clean >&2
        return 1
      }
      left+=("$path")
      set_entry goal "$path" "" || bad=x
    fi
  done < <(ignored_additions "$from" "$goal")
  if ((${#left[@]})); then
    goal="$(GIT_INDEX_FILE="$WORK/goal" git write-tree)" || bad=x
    printf '  not pulled (ignored here): %s\n' "${left[@]}" | clean
    [[ -z "$bad" ]] || {
      rm -f -- "$CONFLICTS"
      echo "ERROR: cannot build the tree to apply; nothing was applied and the pull is offered again" >&2
      return 1
    }
  fi
  git diff --binary --no-renames --full-index "$from" "$goal" >"$WORK/pull.patch" || {
    rm -f -- "$CONFLICTS"
    echo "ERROR: cannot write the merge as a patch; nothing was applied and the pull is offered again" >&2
    return 1
  }
  mapfile -d '' -t paths < <(git diff --name-only -z --no-renames "$from" "$goal")
  while IFS= read -r -d '' path; do SPARSE["${path:2}"]=x; done < <(git ls-files -t -z | records_from S)
  for path in "${paths[@]}"; do [[ -n "${E_F[$path]-}" ]] || DELETED["$path"]=x; done
  for path in "${paths[@]}"; do
    # Block writes into .git, hooks included, and writes through the symlinks of the host.
    if [[ "$path" == .git || "$path" == .git/* || "$path" == */.git || "$path" == */.git/* ]]; then
      rm -f -- "$CONFLICTS"
      echo "ERROR: nothing was applied: ${path} is under .git, which a pull never writes. 'oshbx discard ${TOP}'" \
        "drops the work of the sandbox" | clean >&2
      return 1
    fi
    if link="$(link_above "$path")"; then
      rm -f -- "$CONFLICTS"
      echo "ERROR: nothing was applied: ${path} would be written through the link ${link}. Remove the link" \
        "(git rm -- ${link}) and pull again" | clean >&2
      return 1
    fi
    if repo="$(repo_above "$path")" && [[ ! -e "$repo/.git" ]]; then
      pull_refused "${repo} is a submodule that is not checked out here, and the merge would write ${path} under it." \
        "Take the submodule out of the index here (git rm --cached -- ${repo}), or drop the work of the sandbox" \
        "with 'oshbx discard ${TOP}'"
      return 1
    fi
    if [[ -n "${SPARSE[$path]-}" ]]; then
      pull_refused "${path} is left out by the sparse checkout here. Run 'git sparse-checkout disable' and pull again"
      return 1
    fi
    if [[ -z "${E_R[$path]-}" && (-e "$path" || -L "$path") && ! -d "$path" ]]; then
      pull_refused "${path} is in the way: it is ignored here, so it is in no tree the merge is built on, and the" \
        "sandbox made a file of it. Move it away, or add it to the repository, and pull again"
      return 1
    fi
    if [[ -d "$path" && ! -L "$path" && -n "${E_F[$path]-}" ]]; then
      left_dirs=()
      while IFS= read -r -d '' e; do
        [[ -n "${DELETED[$e]-}" ]] || left_dirs+=("$e")
      done < <(find "$path" -mindepth 1 \( -type f -o -type l \) -print0)
      if ((${#left_dirs[@]})); then
        pull_refused "${path} is a directory here that still holds ${left_dirs[*]} after the merge, and the sandbox" \
          "made a file of it. Move them out of ${path}, and pull again"
        return 1
      fi
    fi
  done
  if ((${#paths[@]})); then
    # Back up the affected paths, so that oshbx can roll back a failed apply. Clear the old backups first.
    rm -rf -- "$WORK/before"
    for path in "${paths[@]}"; do
      if [[ -e "$path" || -L "$path" ]] &&
        ! { mkdir -p -- "$WORK/before/$(dirname -- "$path")" && cp -pRP -- "$path" "$WORK/before/$path"; }; then
        rm -f -- "$CONFLICTS"
        echo "ERROR: cannot copy ${path} aside before writing the merge (no space left?): nothing was applied and the" \
          "pull is offered again" | clean >&2
        return 1
      fi
    done
    # Defer signals during the apply and the rollback, so that no file ends up half-written.
    traps="$(trap -p INT TERM HUP)"
    trap : INT TERM HUP
    if ! err="$(git -c core.autocrlf=false apply --check --whitespace=nowarn "$WORK/pull.patch" 2>&1)"; then
      trap - INT TERM HUP
      eval "$traps"
      rm -f -- "$CONFLICTS"
      {
        echo "ERROR: nothing was applied: git cannot write the merge into the working tree (a file changed since the" \
          "pull began, or one it may not write). The state is unchanged and the pull is offered again."
        echo "  Yours from before the pull: refs/oshbx-sync/${SANDBOX_NAME}.host"
      } >&2
      [[ -z "$PULLING" ]] ||
        echo "  A file you changed after the interrupted pull keeps its change. Restore it from before the pull" \
          "(git restore --source=refs/oshbx-sync/${SANDBOX_NAME}.host --worktree -- <file>) or as the" \
          "interrupted pull wrote it (--source=refs/oshbx-sync/${SANDBOX_NAME}.merged), then pull and make the" \
          "change again" >&2
      clean <<<"$err" | sed 's/^/  /' >&2
      return 1
    fi
    if ! err="$(git -c core.autocrlf=false apply --whitespace=nowarn "$WORK/pull.patch" 2>&1)"; then
      for path in "${paths[@]}"; do
        [[ -e "$WORK/before/$path" || -L "$WORK/before/$path" ]] || rm -f -- "$path" 2>/dev/null || true
      done
      for path in "${paths[@]}"; do
        [[ -e "$WORK/before/$path" || -L "$WORK/before/$path" ]] || continue
        # Skip the paths that are intact, so that a full disk can't lose an untouched file during the restore.
        as_before "$path" "$WORK/before/$path" && continue
        { rm -f -- "$path" 2>/dev/null || rmdir -- "$path" 2>/dev/null; } &&
          mkdir -p -- "$(dirname -- "$path")" && cp -pRP -- "$WORK/before/$path" "$path" || true
      done
      # Verify at the end, after all the copies ran. A later restore can fill an earlier directory.
      for path in "${paths[@]}"; do
        if [[ -e "$WORK/before/$path" || -L "$WORK/before/$path" ]] && ! as_before "$path" "$WORK/before/$path"; then
          lost+=("$path")
        fi
      done
      rm -f -- "$CONFLICTS"
      trap - INT TERM HUP
      eval "$traps"
      if ((${#lost[@]} == 0)); then
        echo "ERROR: git apply stopped on an error or was interrupted (no space left?). The files are back as they" \
          "were, the state is unchanged and the pull is offered again" >&2
      else
        keep_work
        echo "ERROR: git apply stopped on an error or was interrupted (no space left?). The state is unchanged and" \
          "the pull is offered again" >&2
        echo "  Files not put back as they were (git status shows them): ${lost[*]}." \
          "Their copies from before are in ${WORK}/before" | clean >&2
      fi
      clean <<<"$err" | LC_ALL=C grep -E '^(error|fatal): ' | sed 's/^/  /' >&2 || true
      return 1
    fi
    trap - INT TERM HUP
    eval "$traps"
    # Check the written files against the merged tree. A path that was edited meanwhile only needs to have changed.
    if after="$(snap_tree)"; then
      while IFS= read -r -d '' rec; do E_A["${rec#*$'\t'}"]="${rec%%$'\t'*}"; done < <(entries "$after")
      for path in "${paths[@]}"; do
        if [[ -z "${EDITED[$path]-}" ]]; then
          have="${E_A[$path]-}"
          want="${E_F[$path]-}"
          if [[ -n "${IGNORED[$path]-}" || -n "${FILTERED[$path]-}" ]]; then
            # snap_tree skips or transforms these paths. Hash what is on disk instead.
            if [[ -L "$path" ]]; then
              have="$(printf '%s' "$(readlink -- "$path")" | git hash-object --stdin)"
            elif [[ -n "${FILTERED[$path]-}" ]]; then
              have="$(git -c core.autocrlf=false hash-object --no-filters -- "$path" 2>/dev/null)"
            else have="$(git -c core.autocrlf=false hash-object -- "$path" 2>/dev/null)"; fi
            want="${want#* }"
          fi
          [[ "$have" == "$want" ]] || wrong+=("$path")
        elif [[ "${E_A[$path]-}" == "${E_C[$path]-}" ]]; then
          wrong+=("$path")
        fi
      done
    else
      echo "WARNING: cannot check the written files (git cannot read the working tree); meant to write:" \
        "refs/oshbx-sync/${SANDBOX_NAME}.merged" >&2
    fi
  fi
  if ((${#wrong[@]})); then
    printf '%s\n' \
      "ERROR: not as the merge meant to write them (a filter, or something wrote them meanwhile): ${wrong[*]}." \
      "  Meant: refs/oshbx-sync/${SANDBOX_NAME}.merged." \
      "  Yours from before the pull: refs/oshbx-sync/${SANDBOX_NAME}.host" \
      "  The state is unchanged and the pull is offered again" | clean >&2
    return 1
  fi
  if [[ -f "$out/repo.bundle" ]]; then
    # HEAD can already be at $tip when an interrupted pull fast-forwarded before it stopped.
    if [[ -n "$ff" && ("$(git rev-parse HEAD)" == "$head0" || "$(git rev-parse HEAD)" == "$tip") &&
      "$(git rev-parse --abbrev-ref HEAD)" == "$branch0" ]] && ! git rev-parse -q --verify MERGE_HEAD >/dev/null &&
      ! git rev-parse -q --verify CHERRY_PICK_HEAD >/dev/null && ! git rev-parse -q --verify REVERT_HEAD >/dev/null &&
      ! git rev-parse -q --verify REBASE_HEAD >/dev/null &&
      ((half == 0)) && git merge-base --is-ancestor "$head0" "$tip" && git reset -q "$tip"; then
      echo "  fast-forward $branch0 to $tip"
    else
      echo "  $branch0 not fast-forwarded (a merge or a rebase is in progress, the branch moved since launch, a file" \
        "is both staged and modified here, or the sandbox's commits sit elsewhere). Commits kept in ${ref#refs/}:" \
        "git merge ${ref#refs/} once the changes applied here are committed"
    fi
  elif [[ "$(git rev-parse HEAD)" != "$tip" ]]; then
    echo "  no new commits in the sandbox (it is at $(clean <<<"$tip")): $branch0 keeps its commit"
  fi
  while IFS= read -r -d '' rec; do
    [[ "$rec" == *$'\t'* ]] || continue
    CONF["${rec#*$'\t'}"]=x
  done <"$WORK/merge"
  for path in "${!BACK[@]}"; do CONF["$path"]=x; done
  if ((${#CONF[@]})); then
    if index_free; then
      free=x
      while IFS= read -r -d '' rec; do HENT["${rec#*$'\t'}"]="${rec%%$'\t'*}"; done < <(entries HEAD)
      while IFS= read -r -d '' rec; do
        e="${rec%%$'\t'*}"
        IDX["${rec#*$'\t'}"]="${e% *}"
      done < <(git ls-files -s -z)
    fi
    # Leave out stages over a merge of the user, nested repos and unique staged versions. Keep them off the record.
    for path in "${!CONF[@]}"; do
      if [[ -z "$free" ]]; then
        SKIP["$path"]=x
      elif repo_above "$path" >/dev/null; then
        SKIP["$path"]=x
      elif [[ -n "${IDX[$path]-}" && "${IDX[$path]}" != "${HENT[$path]-}" &&
        "${IDX[$path]}" != "${E_O[$path]-}" ]]; then
        SKIP["$path"]=x
      fi
    done
    # Run after the fast-forward, because git reset rebuilds the index.
    write_stages "$WORK/stages" SKIP
    if [[ -s "$WORK/stages" ]] && ! git update-index -z --index-info <"$WORK/stages" 2>"$WORK/err"; then
      clean <"$WORK/err" >&2
      printf 'pulling=1\n' >"$CONFLICTS"
      echo "ERROR: git could not write its index (locked by a git command of yours, or by a stale lock). The changes" \
        "are applied, but the conflicts are not recorded yet and the state is unchanged. Pull again once the lock" \
        "is gone: that pull goes on from where this one stopped" >&2
      return 1
    fi
    # List the conflicts in the index first, and then the ones that aren't recorded. BACK entries keep the host version.
    pending=$((${#CONF[@]} - ${#SKIP[@]}))
    {
      printf 'final=%s\nr=%s\n' "$final" "$pending"
      for path in "${!CONF[@]}"; do
        [[ -n "${SKIP[$path]-}" ]] || printf '%s\0' "$path"
      done
      for path in "${!SKIP[@]}"; do
        if [[ -n "${BACK[$path]-}" ]]; then kept+=" ${path}"; else
          printf '%s\0' "$path"
          pending=$((pending + 1))
          late+=" ${path}"
        fi
      done
    } >"$CONFLICTS"
  else
    rm -f -- "$CONFLICTS"
  fi
  sed 's/^/  /' "$WORK/messages"
  for path in "${!BACK[@]}"; do
    if [[ "${BACK[$path]}" == kept ]]; then
      echo "CONFLICT (kept yours): ${path} decides what oshbx carries; the sandbox's version is in stage 3"
    elif [[ "${BACK[$path]}" == filtered ]]; then
      echo "CONFLICT (kept yours): ${path} goes through the clean filter here, which the sandbox does not have;" \
        "the sandbox's version is in stage 3"
    elif [[ -n "${E_N[$path]-}" ]]; then
      echo "CONFLICT (undone): the sandbox set ${path} back to its committed state; yours is kept"
    else
      echo "CONFLICT (undone): the sandbox deleted ${path}, which holds work you had not committed; yours is kept"
    fi
  done | clean
  if ((pending)); then
    mapfile -d '' -t open < <(tail -n +3 "$CONFLICTS")
    echo "${pending} to resolve; git status shows them. oshbx refuses to pull, push or start until then:"
    resolve_hint "${open[@]}"
    [[ -z "$late" ]] ||
      echo "  not in the index (a staged version was kept, a merge of your own is in progress, or the file is inside" \
        "a repository of its own):${late}" | clean >&2
  fi
  [[ -z "$kept" ]] ||
    echo "  not in the index, and kept as yours, so there is nothing for you to resolve:${kept}" | clean >&2
  # Record the tip of the sandbox as the base of the next pull, even when the pull parked commits.
  save_state "$branch0" "$tip" "$now" || {
    # Mark the pull as interrupted, so that the next pull resumes from .host and doesn't apply over written files.
    printf 'pulling=1\n' >"$CONFLICTS"
    echo "ERROR: cannot write the state file ${STATE}: the changes are applied, but the old state remains and offers" \
      "them again at the next pull. Keep the state file while the sandbox has newer work" >&2
    return 1
  }
  rsh anchor "$TARGET" "$now" ||
    echo "WARNING: ${SANDBOX_NAME} does not keep the tree of this pull under a ref: a git gc in it can make the" \
      "next pull fail" >&2
  log "done: state file updated"
}

# Before a discard, save the worktree of the sandbox under a ref refs/oshbx-sync/*.discarded-*.
keep_tree() {
  local base head0 branch0 now="" c ff="" out="" ref fmt parent
  local empty
  empty="$(git hash-object -t tree --stdin </dev/null)"
  base=$empty head0=$empty branch0=""
  if [[ -f "$STATE" ]]; then
    base="$(state base_tree)"
    [[ -n "$base" ]] || return 0
    is_id "$base" || base=$empty
    head0="$(state host_head)"
    branch0="$(state branch)"
  fi
  # Diff against the empty tree when git gc removed the saved base in the sandbox.
  fmt="$(git rev-parse --show-object-format)"
  rsh snap "$TARGET" "$base" "$head0" "$branch0" "$fmt" ||
    rsh snap "$TARGET" "$empty" "$empty" "" "$fmt" || return 1
  fetch || return 1
  [[ -s "$out/worktree.pack" ]] || return 0
  git index-pack --stdin <"$out/worktree.pack" >/dev/null 2>&1 || return 1
  # Put it on top of the last commit of the checkout, so that git log and git show reach the commits of the sandbox.
  parent="$head0"
  if [[ -f "$out/repo.bundle" ]]; then
    git fetch -q "$out/repo.bundle" HEAD 2>/dev/null && parent="$(git rev-parse FETCH_HEAD)" || parent=""
  fi
  if [[ -n "$parent" ]] && git cat-file -e "$parent^{commit}" 2>/dev/null; then
    now="$(git -c user.name=oshbx -c user.email=oshbx@invalid -c commit.gpgsign=false commit-tree "$now" -p "$parent" \
      -m "oshbx: worktree of ${SANDBOX_NAME} at discard")" || return 1
  fi
  ref="refs/oshbx-sync/$SANDBOX_NAME.discarded-$(date +%Y%m%d-%H%M%S)"
  git update-ref "$ref" "$now" && echo "  ${TARGET}: its tree is kept in ${ref}"
}
