# shellcheck shell=bash

# What a push sends although git ignores it, from the top level, as with_paths lists it. WITH_SENT gets the files,
# which stage_dir copies. WITH_HIDDEN gets the same as a listing with the directory flag, for the sandbox checkout.
WITH_SENT=() WITH_HIDDEN=()

gone() {
  GONE=$1
  echo "ERROR: ${SANDBOX_NAME}:${TARGET} is gone: its unsynced changes are lost" >&2
  rm -f -- "$CONFLICTS"
  # Keep the project's state file empty so that oshbx still knows the sandbox. Remove the extra-checkout ones.
  if [[ "$1" == checkout && "$STATE" != "$STATE_DIR/$SANDBOX_NAME.env" ]]; then
    rm -f -- "$STATE"
  else
    save_state "" "" ""
  fi
}

unknown_sandbox() {
  die "${SANDBOX_NAME} exists, but oshbx has no state file for it: nothing was $1." \
    "Run 'oshbx discard ${TOP}' to save its project checkout under a ref and forget it, then run oshbx again"
}

unknown_or_gone() {
  local rc=0
  work_dir
  sandbox_info >/dev/null || rc=$?
  ((rc == 0)) && unknown_sandbox "$1"
  return "$rc"
}

# Stage tracked and non-ignored files under $WORK/upload/<name> so upload runs by absolute path.
stage_upload() {
  STAGE="$WORK/upload/${TARGET##*/}"
  rm -rf -- "$WORK/upload"
  mkdir -p -- "$STAGE"
  stage_dir "$PWD" ""
}

# Filter NUL-separated paths from stdin to real subdirectories under $1, as git lists nested repos by dir alone.
own_repos() {
  local f
  while IFS= read -r -d '' f; do
    f="${f%/}"
    [[ -d "$1/$f" && ! -L "$1/$f" ]] || continue
    printf '%s\0' "$f"
  done
}

# Copy the files named ${@:2}, which lie in the working directory, into the directory $1.
copy_run() {
  ((${#} > 1)) || return 0
  mkdir -p -- "$1" && cp -pP -- "${@:2}" "$1/"
}

stage_dir() {
  local dir=$1 rel=$2 f p d=""
  local -a listed=() repos=() batch=()
  # The paths from the with option go in from the top level alone, in WITH_SENT, which with_paths fills in.
  mapfile -d '' -t listed < <(
    git -C "$dir" ls-files -z --cached --others --exclude-standard
    printf '%s\0' "${WITH_SENT[@]}"
  )
  mapfile -d '' -t repos < <(printf '%s\0' "${listed[@]}" | own_repos "$dir")
  mkdir -p -- "$STAGE/$rel"
  # Skip nested dirs, deleted-on-disk index entries, and empty elements from empty arrays. Keep symlinks.
  # One cp per directory. GNU tar alone takes a null flag and GNU cp a parents flag, which did this in one go.
  (
    cd -- "$dir" && for f in "${listed[@]}"; do
      [[ -z "$f" || (-d "$f" && ! -L "$f") || (! -e "$f" && ! -L "$f") ]] && continue
      p="${f%/*}"
      [[ "$p" != "$f" ]] || p=.
      if [[ "$p" != "$d" ]]; then
        copy_run "$STAGE/$rel/$d" "${batch[@]}" || exit 1
        d="$p"
        batch=()
      fi
      batch+=("$f")
    done
    copy_run "$STAGE/$rel/$d" "${batch[@]}" || exit 1
  ) || die "cannot copy the files of ${dir} for the upload"
  while IFS= read -r -d '' f; do
    [[ -n "$f" ]] || continue
    if [[ -e "$dir/$f/.git" ]]; then
      stage_dir "$dir/$f" "${rel:+$rel/}$f"
    else
      if ! {
        mkdir -p -- "$STAGE/$rel/$f" &&
          tar -C "$dir/$f" --exclude=.git -cf - . | tar -C "$STAGE/$rel/$f" -xf -
      }; then die "cannot copy ${dir}/${f} for the upload"; fi
    fi
  done < <(printf '%s\0' "${repos[@]}")
}

# Read a NUL-separated git listing into the array $1. Through a file: a failed git must stop the push.
git_read() {
  git "${@:2}" >"$WORK/with" || die "cannot list the paths that --with or oshbx.with name"
  mapfile -d '' -t "$1" <"$WORK/with"
}

# Read into $1 what ls-files lists in the scratch index under the pathspec $2.
index_lists() {
  GIT_INDEX_FILE="$WORK/with.index" git ls-files -z -- "$2" >"$WORK/with" || die "cannot read the pattern ${2}"
  mapfile -d '' -t "$1" <"$WORK/with"
}

# Add what git ignores under the pathspecs ${@} to WITH_HIDDEN, the sandbox's ignore file. A directory counts
# where git ignores it in full. The directory flag fails under a nested repository: the plain listing serves then.
hidden_under() {
  local s
  local -a ign=()
  if ! git ls-files -z --others --ignored --exclude-standard --directory -- "$@" >"$WORK/with" 2>/dev/null; then
    git ls-files -z --others --ignored --exclude-standard -- "$@" >"$WORK/with" ||
      die "cannot list the paths that --with or oshbx.with name"
  fi
  mapfile -d '' -t ign <"$WORK/with"
  for s in "${ign[@]}"; do
    [[ "$s" != */ ]] || git check-ignore --no-index -q -- "${s%/}" 2>/dev/null || continue
    WITH_HIDDEN+=("$s")
  done
}

# Add what the shell glob $1 matches below the top level $2 to WITH_SENT and WITH_HIDDEN.
# $3 ends the message of a refusal.
with_pattern() {
  local p r s m has
  local -a sent=() below=() dirs=() repos=() inner=() hit=() files=() keep=()
  local -A seen=() unsent=()
  if [[ "$1" =~ ^[*/.?]+$ ]]; then
    die "not sending the pattern '${1}': it is wildcards alone, and every ignored path would go in." \
      "Name the files or the directory to send${3:+. $3}"
  fi
  git_read sent ls-files -z --others --ignored --exclude-standard -- ":(glob)$1"
  git_read below ls-files -z --others --ignored --exclude-standard -- ":(glob)$1/**"
  # A directory above a matched path matches the pattern too.
  for p in "${below[@]}"; do
    if [[ "$p" == */ ]]; then p="${p%/}"; else p="${p%/*}"; fi
    while :; do
      [[ -z "${seen[$p]+x}" ]] || break
      seen[$p]=1
      dirs+=("$p")
      [[ "$p" == */* ]] || break
      p="${p%/*}"
    done
  done
  # ls-files lists a nested repository by its directory alone. To ask which directories the pattern matches,
  # put each candidate directory, as a file inside it, and each file of those repositories in a scratch index.
  for s in "${sent[@]}"; do [[ "$s" != */ ]] || repos+=("${s%/}"); done
  for r in "${repos[@]}"; do
    git_read files -C "$2/$r" ls-files -z --cached --others --exclude-standard
    for s in "${files[@]}"; do inner+=("$r/${s%/}"); done
  done
  [[ -n "${EMPTY_TREE:-}" ]] || EMPTY_TREE="$(git hash-object -t tree --stdin </dev/null)"
  rm -f -- "$WORK/with.index"
  {
    for p in "${dirs[@]}"; do printf '100644 %s\t%s/.oshbx-with\n' "$EMPTY_TREE" "$p"; done
    for p in "${inner[@]}"; do printf '100644 %s\t%s\n' "$EMPTY_TREE" "$p"; done
  } | GIT_INDEX_FILE="$WORK/with.index" git update-index --index-info || die "cannot read the pattern '${1}'"
  index_lists hit ":(glob)${1%/}/.oshbx-with"
  hit=("${hit[@]%/.oshbx-with}")
  index_lists files ":(glob)$1"
  # ls-files over-lists nested repositories. Drop each one the pattern matches neither by name nor by a file.
  for r in "${repos[@]}"; do
    has=0
    for m in "${hit[@]}" "${files[@]}"; do [[ "$m" != "$r" && "$m" != "$r/"* ]] || has=1; done
    ((has)) || unsent[$r]=1
  done
  for s in "${sent[@]}"; do [[ -n "${unsent[${s%/}]+x}" ]] || keep+=("$s"); done
  for m in "${hit[@]}"; do
    [[ ! -e "$2/$m/.git" ]] || continue
    has=0
    for s in "${keep[@]}"; do [[ "$s" != "$m/"* ]] || has=1; done
    ((has)) ||
      die "not sending the pattern '${1}': it matches the directory ${m} and nothing below it, and a directory" \
        "goes in by its name. Name it, as --with ${m}${3:+. $3}"
  done
  ((${#keep[@]})) || die "no path that git ignores matches the pattern '${1}'${3:+. $3}"
  WITH_SENT+=("${keep[@]}")
  hidden_under ":(glob)$1"
}

# Sort the path $1, below the top level $2, into what a push sends: names together, each pattern on its own.
# $3 ends the message of a refusal.
with_path() {
  local dir rel
  if is_pattern "$1"; then
    # The text before the first wildcard includes a directory that must exist. It may mean the top level itself.
    [[ "$1" =~ ^([^*?]*) ]]
    rel="${BASH_REMATCH[1]}"
    [[ "$rel" != / ]] || die "not sending ${1}: it is outside the repository ${2}${3:+. $3}"
    dir="${rel%/*}"
    [[ -d "$dir" ]] || die "not sending the pattern '${1}': ${dir} isn't on the host${3:+. $3}"
    [[ "$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)" == "$2" ]] ||
      die "not sending ${1}: it is outside the repository ${2}${3:+. $3}"
    rel="$(git -C "$dir" rev-parse --show-prefix)${1#"$dir"/}"
    [[ "/$rel/" != *"/../"* ]] || die "not sending ${1}: it is outside the repository ${2}${3:+. $3}"
    with_pattern "$rel" "$2" "$3"
    return
  fi
  dir="$(dirname -- "$1")"
  [[ "$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)" == "$2" ]] ||
    die "not sending ${1}: it is outside the repository ${2}${3:+. $3}"
  # bash takes the last word itself, as basename implementations disagree on dir/.
  [[ "$1" =~ ([^/]+)/*$ ]]
  rel="$(git -C "$dir" rev-parse --show-prefix)${BASH_REMATCH[1]}"
  [[ "$rel" != ".." ]] || die "not sending ${1}: it is outside the repository ${2}${3:+. $3}"
  if [[ "$rel" == "." || "$rel" == */.. ]]; then
    die "not sending ${1}: it is the repository itself, and every ignored path would go in." \
      "Name the paths one by one${3:+. $3}"
  fi
  names+=(":(literal)$rel")
}

# Collect the paths from the top level that oshbx.with and then the with option name. One that can't go in stops oshbx
# before anything touches the sandbox.
with_paths() {
  local p top
  local -a names=() sent=()
  WITH_SENT=() WITH_HIDDEN=()
  top="$(git rev-parse --show-toplevel)"
  while IFS= read -r p; do
    is_pattern "$p" || [[ -e "$p" || -L "$p" ]] ||
      die "no path ${p} to send: oshbx.with names it. Take the path out with" \
        "'git config --local --unset oshbx.with ${p}'"
    with_path "$PWD/$p" "$top" "Take the path out with 'git config --local --unset oshbx.with ${p}'"
  done < <(git config --local --get-all oshbx.with || true)
  for p in "${WITH[@]}"; do with_path "$p" "$top" ""; done
  ((${#names[@]})) || return 0
  git_read sent ls-files -z --others --ignored --exclude-standard -- "${names[@]}"
  WITH_SENT+=("${sent[@]}")
  hidden_under "${names[@]}"
}

push() {
  local old head branch base commit range=() deleted=() rc=0 k v STAGE=""
  work_dir
  with_paths
  start_sandbox || rc=$?
  if ((rc == 2)); then
    gone sandbox
    echo "run 'oshbx ${TOP}' to create it again" >&2
    return 1
  fi
  ((rc == 0)) || die "cannot start ${SANDBOX_NAME} to push into it (run 'oshbx ${TOP}' first)"
  if [[ -f "$STATE" ]]; then
    pull || die "not pushing: the pull failed"
    conflicts_pending && die "not pushing: resolve the conflicts of the pull first"
    old="$(state host_head)"
    # Clear state before overwriting the sandbox so oshbx never builds a pull on a failed push.
    save_state "" "" ""
  else
    old=""
  fi
  branch="$(git rev-parse --abbrev-ref HEAD)"
  head="$(git rev-parse HEAD)"
  # Turn off rename detection so staged renames delete the old path before uploading the new one.
  mapfile -d '' -t deleted < <(git diff --name-only -z --no-renames --diff-filter=D HEAD)
  log "push $PWD -> $SANDBOX_NAME:$TARGET ($branch at $head)"
  if sx -- git -C "$TARGET" cat-file -e "${head}^{commit}" 2>/dev/null; then
    commit="$head"
  else
    range=()
    [[ -n "$old" ]] && sx -- git -C "$TARGET" cat-file -e "${old}^{commit}" 2>/dev/null && range=("^$old")
    git bundle create "$WORK/repo.bundle" HEAD "${range[@]}"
    sx -- mkdir -p /sandbox/.oshbx-sync
    up "$WORK/repo.bundle" /sandbox/.oshbx-sync --no-git-ignore
    commit=FETCH_HEAD
  fi
  rsh prepare "$TARGET" "$branch" "$commit" "$(git rev-parse --show-object-format)" "${WITH_HIDDEN[@]}"
  ((${#deleted[@]})) && sx --workdir "$TARGET" -- rm -rf -- "${deleted[@]}"
  stage_upload
  # OpenShell refuses uploading an empty directory.
  if [[ -n "$(ls -A "$STAGE")" ]]; then up "$STAGE" "${TARGET%/*}" --no-git-ignore; fi
  # Run all push_clean hooks before any push_post so plugins can't delete each other's installs.
  if [[ -z "${SKIP_PUSH_HOOKS:-}" ]]; then
    run_hook push_clean
    run_hook push_post
  fi
  base="$(rsh tree "$TARGET")"
  is_id "$base" ||
    die "cannot read the tree of ${SANDBOX_NAME}:${TARGET}: the sandbox printed no tree id." \
      "Delete the sandbox with 'openshell sandbox delete ${SANDBOX_NAME}' and run oshbx again"
  push_check "$base"
  for k in user.name user.email; do
    if v="$(git config "$k")" && [[ -n "$v" ]]; then sx -- git -C "$TARGET" config "$k" "$v"; fi
  done
  # Reset origin to the host's URL without its user or password.
  v="$(git remote get-url origin 2>/dev/null)" || v=""
  sx -- git -C "$TARGET" remote remove origin >/dev/null 2>&1 || true
  [[ -z "$v" ]] || sx -- git -C "$TARGET" remote add origin "$(sed -E 's#^(https?://)[^/]*@#\1#' <<<"$v")"
  save_state "$branch" "$head" "$base"
  log "pushed: $branch at $head"
}

# Warn about files omitted or altered by upload, ignoring clean-filtered paths that differ on disk.
push_check() {
  local host rec path
  local -a skipped=() changed=()
  local -A there=() filters=()
  host="$(snap_tree)" || return 0
  [[ "$host" != "$1" ]] || return 0
  # Query ls-tree in the sandbox because the host doesn't hold the sandbox's tree object.
  sx -- git -C "$TARGET" ls-tree -r -z "$1" >"$WORK/there" 2>/dev/null || return 0
  while IFS= read -r -d '' rec; do there["${rec#*$'\t'}"]="${rec%%$'\t'*}"; done <"$WORK/there"
  while IFS= read -r -d '' rec; do
    path="${rec#*$'\t'}"
    [[ "${there[$path]-}" == "${rec%%$'\t'*}" ]] || skipped+=("$path")
  done < <(git ls-tree -r -z "$host")
  ((${#skipped[@]})) || return 0
  while IFS= read -r -d '' path; do filters["$path"]=x; done < <(filtered_paths < <(printf '%s\0' "${skipped[@]}"))
  for path in "${skipped[@]}"; do [[ -n "${filters[$path]-}" ]] || changed+=("$path"); done
  ((${#changed[@]})) || return 0
  echo "WARNING: ${SANDBOX_NAME} does not hold these as they are here (the upload left them out or changed them)" >&2
  printf '  %s\n' "${changed[@]:0:20}" | clean >&2
  ((${#changed[@]} <= 20)) || echo "  and $((${#changed[@]} - 20)) more" >&2
}

discard() {
  local st dir target rc=0 r
  work_dir
  start_sandbox || rc=$?
  if ((rc == 2)); then
    GONE=sandbox
    if driver_has driver_volumes_rm_synced; then
      driver_call driver_volumes_rm_synced
    fi
    echo "${SANDBOX_NAME} is gone: there was nothing left to keep" >&2
    if driver_has driver_volumes_leftover; then
      driver_call driver_volumes_leftover
    fi
  elif ((rc != 0)); then
    echo "WARNING: ${SANDBOX_NAME} does not start: its work is dropped" >&2
  else
    log "keeping what ${SANDBOX_NAME} still holds"
    keep_tree || echo "  ${TARGET}: its tree is unreadable, so it is not kept" >&2
    for st in "$STATE_DIR/$SANDBOX_NAME."*.env; do
      [[ -f "$st" ]] || continue
      dir="$(state dir "$st")"
      rc=0
      target="$(checkout_target "$st")" || rc=$?
      ((rc != 2)) || continue
      if ((rc != 0)); then
        echo "  ${st##*/}: its tree is not kept" >&2
        continue
      fi
      r=0
      in_checkout "$dir" "$st" "$target" keep_tree || r=$?
      ((r == 0)) || echo "  ${st##*/}: its tree is unreadable (is ${dir} still a checkout?), so it is not kept" >&2
    done
  fi
  rm -f -- "$CONFLICTS" "$STATE_DIR/$SANDBOX_NAME."*.env "$STATE_DIR/$SANDBOX_NAME."*.conflicts
  if ((rc == 2)); then
    rm -f -- "$STATE"
  else
    save_state "" "" ""
  fi
  log "discarded: the next oshbx starts ${SANDBOX_NAME} from your working tree"
}

# Run a command for an extra checkout: $1 host, $2 state, $3 target.
# Returns 2 when missing, 3 when locked and 4 when the sandbox no longer exists.
in_checkout() (
  local id="${2#"$STATE_DIR/$SANDBOX_NAME."}" rc
  # Lock per plugin and id, because sandboxes can share one extra checkout.
  { exec 8>"$STATE_DIR/${id%.env}.lock"; } 2>/dev/null ||
    die "cannot write in ${STATE_DIR} (another user owns it, or there is no space left)"
  flock -n 8 || {
    echo "ERROR: checkout ${id%.env} is being synced by another oshbx session; try again when it is done" >&2
    exit 3
  }
  [[ -e "$1/.git" ]] || exit 2
  cd -- "$1" || exit 2
  local STATE="$2" CONFLICTS="${2%.env}.conflicts" SKIP_PUSH_HOOKS=1 WITH=()
  local TARGET="$3"
  shift 3
  "$@"
  rc=$?
  [[ "$GONE" == sandbox ]] && exit 4
  exit "$rc"
)

# Delete the sandbox $SANDBOX_NAME, given $1 its repository on the host and $2 its phase.
# unless someone uses it or it holds work.
prune_one() (
  local top=$1 phase=${2:-Unknown} st rc=0 pushed=""
  trap '[[ -z "$SANDBOX_UP" ]] || stop_sandbox' EXIT
  { exec 7>"$STATE_DIR/$SANDBOX_NAME.sync.lock"; } 2>/dev/null ||
    die "cannot write in ${STATE_DIR} (another user owns it, or there is no space left)"
  flock -n 7 || {
    echo "skipped: ${SANDBOX_NAME}: another oshbx command syncs it; run 'oshbx prune' again once it is done" >&2
    exit 0
  }
  session_runs && {
    echo "skipped: ${SANDBOX_NAME}: a session of $(running_agents | paste -sd' ' -) runs on it" >&2
    exit 0
  }
  [[ "$phase" == Stopped ]] || {
    echo "skipped: ${SANDBOX_NAME}: it is ${phase}, not Stopped (oshbx halt stops it)" >&2
    exit 0
  }
  STATE="$STATE_DIR/$SANDBOX_NAME.env"
  if [[ ! -f "$STATE" ]]; then
    echo "skipped: ${SANDBOX_NAME}: oshbx has no state file for it, so it cannot tell what it holds. Run" \
      "'oshbx discard ${top}' to keep its work, or 'openshell sandbox delete ${SANDBOX_NAME}' to drop it" >&2
    exit 0
  fi
  # Without a push into it, the sandbox can't hold work the host doesn't have.
  for st in "$STATE" "$STATE_DIR/$SANDBOX_NAME".*.env; do
    [[ -f "$st" ]] && pushed+="$(state base_tree "$st")"
  done
  if [[ -n "$pushed" ]]; then
    TARGET="$(state target)"
    start_sandbox || rc=$?
    if ((rc == 2)); then
      GONE=sandbox
    elif ((rc != 0)); then
      echo "skipped: ${SANDBOX_NAME}: it does not start, so oshbx cannot tell what it holds. Delete it with" \
        "'openshell sandbox delete ${SANDBOX_NAME}' once nothing in it is needed" >&2
      exit 0
    elif holds_work; then
      echo "skipped: ${SANDBOX_NAME}: it holds unsynced work or cannot be read. Run 'oshbx pull ${top}' to bring" \
        "the work back, or 'openshell sandbox delete ${SANDBOX_NAME}' to drop it" >&2
      exit 0
    fi
  fi
  if [[ "$GONE" != sandbox ]]; then
    osx sandbox delete "$SANDBOX_NAME" >/dev/null || {
      echo "WARNING: ${SANDBOX_NAME} is not deleted: run 'openshell sandbox delete ${SANDBOX_NAME}'" >&2
      exit 1
    }
    GONE=sandbox
  fi
  forget_state
  printf '%s\n' "$SANDBOX_NAME" >>"$WORK/pruned"
  log "pruned: ${SANDBOX_NAME} (${top})"
)

# Remove the state of $SANDBOX_NAME and the volumes of its checkouts.
forget_state() {
  rm -f -- "$STATE_DIR/$SANDBOX_NAME".*
  if driver_has driver_volumes_rm_synced; then driver_call driver_volumes_rm_synced; fi
  if driver_has driver_volumes_leftover && [[ -z "${PRUNE_VOLUMES:-}" ]]; then
    driver_call driver_volumes_leftover
  fi
}

# Forget a sandbox no longer listed, since an unreadable sandbox has nothing left to give up.
forget_gone() (
  local rc=0
  { exec 7>"$STATE_DIR/$SANDBOX_NAME.sync.lock"; } 2>/dev/null ||
    die "cannot write in ${STATE_DIR} (another user owns it, or there is no space left)"
  flock -n 7 || exit 0
  # The code read the list before the loop, so it still holds a sandbox made since.
  # Forget the sandboxes that OpenShell lacks.
  sandbox_info >/dev/null || rc=$?
  ((rc == 2)) || exit "$rc"
  forget_state
  printf '%s\n' "$SANDBOX_NAME" >>"$WORK/pruned"
  log "forgotten: ${SANDBOX_NAME} (its sandbox is gone)"
)

# Delete the stopped sandboxes without a user and without work. Forget the sandboxes that have disappeared.
prune() {
  local list names name phase repo st failed=0
  local filter='select(.annotations["oshbx-repo"]) | "\(.name)\t\(.phase // "Unknown")\t\(.annotations["oshbx-repo"])"'
  mkdir -p -- "$STATE_DIR"
  work_dir
  : >"$WORK/pruned"
  list="$(sandbox_list)" || die "the OpenShell gateway does not answer"
  names="$(jq -r '.name // empty' <<<"$list")"
  while IFS=$'\t' read -r name phase repo; do
    SANDBOX_NAME=$name
    prune_one "$repo" "$phase" || failed=$((failed + 1))
  done < <(jq -r "$filter" <<<"$list")
  for st in "$STATE_DIR"/osb-*.env; do
    [[ -f "$st" ]] || continue
    name="$(basename -- "$st" .env)"
    [[ "$name" =~ ^osb-[a-z0-9-]{1,5}-[0-9a-f]{8}$ ]] || continue
    grep -qx -F -- "$name" <<<"$names" && continue
    SANDBOX_NAME=$name
    forget_gone || failed=$((failed + 1))
  done
  if [[ -n "${PRUNE_VOLUMES:-}" ]] && driver_has driver_volumes_rm_orphans; then
    # A sandbox under creation has volumes before the listing or the state file knows it.
    # Keep what a command holds the lock of.
    names="$(grep -v -x -F -f "$WORK/pruned" <<<"$names" || true)"
    for st in "$STATE_DIR"/osb-*.env "$STATE_DIR"/osb-*.sync.lock; do
      [[ -f "$st" ]] || continue
      [[ "$st" != *.sync.lock ]] || lock_held "$st" || continue
      name="${st##*/}"
      [[ "$st" != *.sync.lock ]] || name="${name%.sync.lock}"
      names+=$'\n'"${name%.env}"
    done
    driver_call driver_volumes_rm_orphans <<<"$names"
  fi
  if driver_has driver_image_prune && [[ -z "$CFG_FROM$CFG_TEMPLATE" ]]; then
    chain_stages
    chain_inputs
    driver_call driver_image_prune
  fi
  [[ -s "$WORK/pruned" ]] || log "nothing to prune"
  ((failed == 0)) || die "${failed} sandbox(es) could not be pruned: the warnings above say what to do"
}

checkouts_find() {
  local name out rc=0 top id host target
  CHECKOUTS=()
  # Create WORK before running hooks in subshells so they share the parent's scratch dir.
  work_dir
  for name in "${OSHBX_AGENTS[@]}" "${OSHBX_PLUGINS[@]}"; do
    [[ "$(type -t "${name//-/_}_checkouts")" == function ]] || continue
    out="$(capture_hook "$name" checkouts)" || rc=$?
    if ((rc != 0)); then
      echo "WARNING: the checkouts hook of plugin ${name} failed (exit ${rc}); its checkouts are not synced" >&2
      rc=0
      continue
    fi
    while IFS=$'\t' read -r id host target; do
      [[ -n "$id" ]] || continue
      top="$(git -C "$host" rev-parse --show-toplevel 2>/dev/null)" || top=""
      if [[ -z "$top" ]]; then
        echo "WARNING: checkout ${id} of plugin ${name} is not a git checkout at ${host}; it is not synced" >&2
        continue
      fi
      checkout_ok "$name" "$id" "$top" "$target" || continue
      CHECKOUTS+=("$(printf '%s\t%s\t%s\t%s' "$name" "$id" "$top" "$target")")
    done <<<"$out"
  done
  synced_mounts
}

# Mount every synced directory on its own volume so the sandbox user can't rename or remove it.
synced_mounts() {
  local c name id host target
  OSHBX_SYNCED=("$TARGET")
  OSHBX_PLUGIN=oshbx persist_add "$TARGET" checkout
  for c in "${CHECKOUTS[@]}"; do
    IFS=$'\t' read -r name id host target <<<"$c"
    OSHBX_SYNCED+=("$target")
    OSHBX_PLUGIN=oshbx persist_add "$target" "checkout.$name.$id"
  done
}

checkout_ok() {
  local c
  if [[ ! "$2" =~ ^[A-Za-z0-9][A-Za-z0-9-]*$ ]]; then
    echo "WARNING: checkout $2 of plugin $1 is not synced: its id must start with a letter or digit and have" \
      "only letters, digits and - after that" >&2
    return 1
  fi
  # Must sit directly under /sandbox/, an unmovable mount point, and without commas:
  # the oshbx-sync annotation uses the name.
  if [[ ! "$4" =~ ^/sandbox/[^/,]+$ || "$4" == */. || "$4" == */.. ]]; then
    echo "WARNING: checkout $2 of plugin $1 is not synced: $4 is not a directory directly below /sandbox/" >&2
    return 1
  fi
  if [[ "$4" == "$TARGET" || "$4" == "$TARGET/"* || "$3" == "$TOP" || "$3" == "$TOP/"* ]]; then
    echo "WARNING: checkout $2 of plugin $1 overlaps the project (host $3, sandbox $4); it is not synced" >&2
    return 1
  fi
  for c in "${CHECKOUTS[@]}"; do
    if [[ "${c##*$'\t'}" == "$4" ]]; then
      echo "WARNING: checkout $2 of plugin $1 is not synced: ${4} is the sandbox directory of another checkout" >&2
      return 1
    fi
  done
}

# Print target dir from state file $1. Returns 2 for an empty state file and 1 for a missing target=.
checkout_target() {
  local t
  [[ -s "$1" ]] || return 2
  t="$(state target "$1")"
  [[ -n "$t" ]] || {
    echo "ERROR: ${1##*/} comes from an older version and lacks a target= line, so its sandbox directory is unknown." \
      "Pull with that one, or delete the file to drop what the sandbox holds of that checkout" >&2
    return 1
  }
  printf '%s\n' "$t"
}

push_all() {
  local c plugin id host target rc
  if [[ ! -f "$STATE" ]]; then
    rc=0
    unknown_or_gone "pushed into it" || rc=$?
    ((rc == 2)) || return 1
  fi
  # Replace the sandbox if a newly declared synced directory lacks a volume mount.
  rc=0
  unmounted_synced >/dev/null || rc=$?
  ((rc != 0)) || reconcile
  push
  for c in "${CHECKOUTS[@]}"; do
    IFS=$'\t' read -r plugin id host target <<<"$c"
    in_checkout "$host" "$STATE_DIR/$SANDBOX_NAME.$plugin-$id.env" "$target" push
  done
  run_hook push_all_post
}

pull_all() {
  local st dir target rc status=0
  # Create WORK in the parent so extra-checkout subshells don't leak their own scratch dirs.
  work_dir
  pull || status=1
  for st in "$STATE_DIR/$SANDBOX_NAME."*.env; do
    [[ -f "$st" ]] || continue
    rc=0
    target="$(checkout_target "$st")" || rc=$?
    ((rc != 2)) || continue
    ((rc == 0)) || {
      status=1
      continue
    }
    dir="$(state dir "$st")"
    rc=0
    in_checkout "$dir" "$st" "$target" pull || rc=$?
    if ((rc == 2)); then
      echo "WARNING: cannot pull ${st##*/}: its host checkout ${dir} has disappeared." \
        "The work stays in ${SANDBOX_NAME}" >&2
    fi
    if ((rc == 4)); then GONE=sandbox; fi
    ((rc == 0 || rc == 4)) || status=1
  done
  return "$status"
}

# Print the state files of the extra checkouts that sandboxes sync from the directory $1.
checkout_holders() {
  local st
  for st in "$STATE_DIR"/osb-*.env; do
    [[ -f "$st" ]] || continue
    [[ "${st##*/}" =~ ^osb-[a-z0-9-]{1,5}-[0-9a-f]{8}\.[a-z][a-z0-9-]*-[A-Za-z0-9][A-Za-z0-9-]*\.env$ ]] || continue
    [[ "$(state dir "$st")" == "$1" ]] || continue
    printf '%s\n' "$st"
  done
}

# The phase of the sandbox, empty when reading it fails.
sandbox_phase() { sandbox_info 2>/dev/null | awk '/Phase:/{print $NF; exit}'; }

# Pull the checkout in $2 from the sandbox of state file $1 and leave that sandbox unchanged. Runs in a subshell.
pull_holder() (
  local st=$1 dir=$2 rc=0 phase=""
  # Without a push into it, the sandbox can't hold work the host doesn't have.
  [[ -n "$(state base_tree "$st")" ]] || exit 0
  SANDBOX_NAME="${st##*/}"
  SANDBOX_NAME="${SANDBOX_NAME%%.*}"
  # pull gives TOP in its messages, so TOP names the project of the sandbox.
  TOP="$(state dir "$STATE_DIR/$SANDBOX_NAME.env" 2>/dev/null)"
  [[ -n "$TOP" ]] || TOP="$dir"
  TARGET="$(checkout_target "$st")" || holder_fail
  sync_lock || {
    echo "ERROR: another oshbx command has held the sync lock of ${SANDBOX_NAME} for a minute:" \
      "try again when it is done" >&2
    holder_fail
  }
  phase="$(sandbox_phase)"
  in_checkout "$dir" "$st" "$TARGET" pull || rc=$?
  ((rc != 4)) || GONE=sandbox
  # A pull that gave up before it started the sandbox left it stopped.
  [[ -n "$phase" && "$phase" != Ready && "$(sandbox_phase)" == Ready ]] && stop_sandbox
  ((rc == 0)) || holder_fail
)

holder_fail() {
  echo "ERROR: the checkout was not pulled from ${SANDBOX_NAME}, the sandbox of ${TOP}." \
    "Run 'oshbx pull ${TOP}' there, or 'oshbx discard ${TOP}' to forget that sandbox" >&2
  exit 1
}
