# shellcheck shell=bash

# The ignored paths that a push sends, relative to the top level.
# WITH_SENT is for stage_dir, and WITH_HIDDEN is for the sandbox.
WITH_SENT=() WITH_HIDDEN=()

gone() {
  GONE=$1
  echo "ERROR: ${SANDBOX_NAME}:${TARGET} is gone: its unsynced changes are lost" >&2
  rm -f -- "$CONFLICTS"
  # Keep the state file of the project empty, so that oshbx still finds the sandbox.
  # Remove the state files of the extra checkouts.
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

# Stage the tracked files and the files that aren't ignored under $WORK/upload/<name>.
# upload then runs by absolute path.
stage_upload() {
  STAGE="$WORK/upload/${TARGET##*/}"
  rm -rf -- "$WORK/upload"
  mkdir -p -- "$STAGE"
  stage_dir "$PWD" ""
}

# Keep only the NUL-separated paths of stdin that are real directories under $1.
# git lists a nested repo by its directory alone.
own_repos() {
  local f
  while IFS= read -r -d '' f; do
    f="${f%/}"
    [[ -d "$1/$f" && ! -L "$1/$f" ]] || continue
    printf '%s\0' "$f"
  done
}

# Copy the files that ${@:2} names from the working directory into the directory $1.
copy_run() {
  ((${#} > 1)) || return 0
  mkdir -p -- "$1" && cp -pP -- "${@:2}" "$1/"
}

stage_dir() {
  local dir=$1 rel=$2 f p d=""
  local -a listed=() repos=() batch=()
  # The paths of the `with` flag are relative to the top level, and only WITH_SENT adds them here.
  mapfile -d '' -t listed < <(
    git -C "$dir" ls-files -z --cached --others --exclude-standard
    printf '%s\0' "${WITH_SENT[@]}"
  )
  mapfile -d '' -t repos < <(printf '%s\0' "${listed[@]}" | own_repos "$dir")
  mkdir -p -- "$STAGE/$rel"
  # Copy one directory at a time: only GNU cp can make a parent directory.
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

# Read a NUL-separated git listing into the array $1. Read it through a file, because a failed git must stop the push.
git_read() {
  git "${@:2}" >"$WORK/with" || die "cannot list the paths that --with or oshbx.with name"
  mapfile -d '' -t "$1" <"$WORK/with"
}

# Read into the array $1 what ls-files lists in the scratch index under the pathspec $2.
index_lists() {
  GIT_INDEX_FILE="$WORK/with.index" git ls-files -z -- "$2" >"$WORK/with" || die "cannot read the pattern ${2}"
  mapfile -d '' -t "$1" <"$WORK/with"
}

# Add the paths that git ignores under ${@} to WITH_HIDDEN, without the flag that fails on nested repos.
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

# Add the paths that the pattern $1 matches below the top level $2 to the push. $3 ends each error message.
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
  # ls-files lists a nested repo by its directory alone. Match its contents through a scratch index instead.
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
  # Drop the nested repos that the pattern doesn't match by name or by content.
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

# Add the path $1 to what a push sends, and expand each pattern on its own. $3 ends each error message.
with_path() {
  local dir rel
  if is_pattern "$1"; then
    # The text before the first wildcard is a directory that must exist. It can be the top level itself.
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
  # bash takes the last word itself. The basename tools disagree on dir/.
  [[ "$1" =~ ([^/]+)/*$ ]]
  rel="$(git -C "$dir" rev-parse --show-prefix)${BASH_REMATCH[1]}"
  [[ "$rel" != ".." ]] || die "not sending ${1}: it is outside the repository ${2}${3:+. $3}"
  if [[ "$rel" == "." || "$rel" == */.. ]]; then
    die "not sending ${1}: it is the repository itself, and every ignored path would go in." \
      "Name the paths one by one${3:+. $3}"
  fi
  names+=(":(literal)$rel")
}

# Collect the paths from oshbx.with and the `with` flag. A bad path stops oshbx before any upload.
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
  old=""
  if [[ -f "$STATE" ]]; then
    NO_STATE_SAVE=1 pull || die "not pushing: the pull failed"
    conflicts_pending && die "not pushing: resolve the conflicts of the pull first"
    # The pull removes the state file of an extra checkout that it found gone.
    [[ ! -f "$STATE" ]] || old="$(state host_head)"
    # Clear the state before the sandbox is overwritten, so that oshbx never builds a pull on a failed push.
    save_state "" "" ""
  fi
  branch="$(git rev-parse --abbrev-ref HEAD)"
  head="$(git rev-parse HEAD)"
  # Turn off rename detection, so that staged renames delete the old path before they upload the new one.
  mapfile -d '' -t deleted < <(git diff --name-only -z --no-renames --diff-filter=D HEAD)
  log "push $PWD -> $SANDBOX_NAME:$TARGET ($branch at $head)"
  # Without a previous sync, the path can be a link to another repository, and then the probe is skipped.
  if [[ -n "$old" ]] && sx -- git -C "$TARGET" cat-file -e "${head}^{commit}" 2>/dev/null; then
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
  # OpenShell won't upload an empty directory. Upload only a stage with a file in it.
  if [[ -n "$(ls -A "$STAGE")" ]]; then up "$STAGE" "${TARGET%/*}" --no-git-ignore; fi
  # Removals come before installs, plugin by plugin in load order.
  if [[ -z "${SKIP_PUSH_HOOKS:-}" ]]; then
    plugin_phase push_clean OSHBX_CLEAN:clean_line
    plugin_phase push_post OSHBX_COPY:copy_line OSHBX_AFTER_PUSH:after_push_line
  fi
  base="$(rsh tree "$TARGET")"
  is_id "$base" ||
    die "cannot read the tree of ${SANDBOX_NAME}:${TARGET}: the sandbox printed no tree id." \
      "Delete the sandbox with 'openshell sandbox delete ${SANDBOX_NAME}' and run oshbx again"
  push_check "$base"
  for k in user.name user.email; do
    if v="$(git config "$k")" && [[ -n "$v" ]]; then sx -- git -C "$TARGET" config "$k" "$v"; fi
  done
  # Reset origin to the URL of the host, without its user or password.
  v="$(git remote get-url origin 2>/dev/null)" || v=""
  sx -- git -C "$TARGET" remote remove origin >/dev/null 2>&1 || true
  [[ -z "$v" ]] || sx -- git -C "$TARGET" remote add origin "$(sed -E 's#^(https?://)[^/]*@#\1#' <<<"$v")"
  save_state "$branch" "$head" "$base"
  log "pushed: $branch at $head"
}

# Run a clean line of a conf, oshbx_FN in the sandbox. A failure stops the push, because what a clean-up leaves
# behind is what a planted file needs.
clean_line() {
  rsh "$1" || die "the clean-up $1 of ${OSHBX_PLUGIN} failed in ${SANDBOX_NAME}" \
    "run the command again, or 'oshbx plugins disable ${OSHBX_PLUGIN}'"
}

# Run a copy line of a conf, which copies the entries of a host directory into the sandbox.
# Warn when the directory is missing.
copy_line() {
  local line=$1 src dest
  local -a entries=()
  src=${line%%$'\t'*}
  line=${line#*$'\t'}
  dest=${line%%$'\t'*}
  read -r -a entries <<<"${line#*$'\t'}"
  if [[ ! -d "$src" ]]; then
    echo "WARNING: no ${src} on the host, so the sandbox runs without it" >&2
    return 0
  fi
  oshbx_copy_in "$src" "${dest##*/}" "${dest%/*}" "${entries[@]}" ||
    die "cannot copy ${src} into ${SANDBOX_NAME}:${dest}"
}

# Run an after_push line of a conf, oshbx_FN in the sandbox, with its arguments expanded on the host.
# A failure only warns.
after_push_line() {
  local line=$1 fn raw
  local -a args=()
  fn=${line%%$'\t'*}
  raw=${line#*$'\t'}
  conf_expand raw "$raw" || die "the plugin ${OSHBX_PLUGIN}: after_push ${fn} ${raw}: ${CONF_WHY}"
  read -r -a args <<<"$raw"
  rsh "$fn" "${args[@]}" ||
    echo "WARNING: the after_push line ${fn} of ${OSHBX_PLUGIN} failed in the sandbox; the push goes on" >&2
}

# Warn when the upload left files out or changed them, with clean filters aside.
push_check() {
  local host rec path
  local -a skipped=() changed=()
  local -A there=() filters=()
  host="$(snap_tree)" || return 0
  [[ "$host" != "$1" ]] || return 0
  # Query ls-tree in the sandbox, because the host doesn't have the tree object of the sandbox.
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
    echo "${SANDBOX_NAME} is gone: there was nothing left to keep" >&2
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
    # The sandbox is up. Save what the plugins persist and cache, unless all of it goes with it.
    [[ -n "$DISCARD_STATE" ]] || state_save discard || true
  fi
  rm -f -- "$CONFLICTS" "$STATE_DIR/$SANDBOX_NAME."*.env "$STATE_DIR/$SANDBOX_NAME."*.conflicts
  if ((rc == 2)); then
    rm -f -- "$STATE"
    if [[ -n "$DISCARD_STATE" ]]; then state_forget; else state_kept; fi
  else
    save_state "" "" ""
    [[ -z "$DISCARD_STATE" ]] || state_forget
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
  # With NO_STATE_SAVE, only the pull of the project saves the plugin state.
  # shellcheck disable=SC2034  # read by pull in lib/oshbx/pull.sh
  local STATE="$2" CONFLICTS="${2%.env}.conflicts" SKIP_PUSH_HOOKS=1 WITH=() NO_STATE_SAVE=1
  local TARGET="$3"
  shift 3
  "$@"
  rc=$?
  [[ "$GONE" == sandbox ]] && exit 4
  exit "$rc"
)

# Delete the sandbox $SANDBOX_NAME ($1 is its host repository, $2 its phase) unless someone uses it or it has work.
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
    echo "skipped: ${SANDBOX_NAME}: a session of $(running_harnesses | paste -sd' ' -) runs on it" >&2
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
  # Without a push into it, the sandbox can't have work that the host doesn't have.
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
        "the work back, or 'openshell sandbox delete ${SANDBOX_NAME}' to drop it.$(unsynced_note)" >&2
      exit 0
    elif ! state_save; then
      # The only copy of what the plugins persist is in the sandbox.
      echo "skipped: ${SANDBOX_NAME}: what the plugins persist in it is not saved, so it stays. Run" \
        "'oshbx pull ${top}' to save it, then prune again" >&2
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

# Remove the state files of $SANDBOX_NAME, but keep the saved plugin state.
forget_state() {
  local f
  # The file of the sync lock stays. This code holds that lock on descriptor 7, and to unlink the file would let
  # the next command lock another file.
  for f in "$STATE_DIR/$SANDBOX_NAME".*; do
    [[ -d "$f" || "$f" == *.sync.lock ]] || rm -f -- "$f"
  done
  if [[ -n "${PRUNE_STATE:-}" ]]; then state_forget; else state_kept; fi
}

# Forget a sandbox that OpenShell no longer lists.
forget_gone() (
  local rc=0
  { exec 7>"$STATE_DIR/$SANDBOX_NAME.sync.lock"; } 2>/dev/null ||
    die "cannot write in ${STATE_DIR} (another user owns it, or there is no space left)"
  flock -n 7 || exit 0
  # Ask OpenShell again. The listing was read before the loop, and a sandbox created since is missing from it.
  sandbox_info >/dev/null || rc=$?
  ((rc == 2)) || exit "$rc"
  forget_state
  printf '%s\n' "$SANDBOX_NAME" >>"$WORK/pruned"
  log "forgotten: ${SANDBOX_NAME} (its sandbox is gone)"
)

# Delete the stopped sandboxes without a user and without work. Forget the sandboxes that have disappeared.
prune() {
  local list names name phase repo st failed=0
  # Add the directories of the saved state, with the state flag alone.
  local -a gone=("$STATE_DIR"/*.env)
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
  [[ -z "${PRUNE_STATE:-}" ]] || gone+=("$STATE_DIR"/*.state)
  for st in "${gone[@]}"; do
    [[ -f "$st" || -d "$st" ]] || continue
    name="$(basename -- "$st")"
    name="${name%.env}"
    name="${name%.state}"
    [[ "$name" =~ ^${SANDBOX_NAME_PATTERN}$ ]] || continue
    grep -qx -F -- "$name" <<<"$names" && continue
    SANDBOX_NAME=$name
    forget_gone || failed=$((failed + 1))
  done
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
  # Create WORK before hooks run in subshells, so that they share the scratch directory of the parent.
  work_dir
  for name in "${OSHBX_PLUGINS[@]}"; do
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

# Fill OSHBX_SYNCED with the plain directories that oshbx syncs into. The sandbox user can move them.
synced_mounts() {
  local c name id host target
  OSHBX_SYNCED=("$TARGET")
  for c in "${CHECKOUTS[@]}"; do
    IFS=$'\t' read -r name id host target <<<"$c"
    OSHBX_SYNCED+=("$target")
  done
}

checkout_ok() {
  local c
  if [[ ! "$2" =~ ^[A-Za-z0-9][A-Za-z0-9-]*$ ]]; then
    echo "WARNING: checkout $2 of plugin $1 is not synced: its id must start with a letter or digit and have" \
      "only letters, digits and - after that" >&2
    return 1
  fi
  # The target must be directly under /sandbox/, a mount point that can't move. Its name must have no commas,
  # because the oshbx-sync annotation uses them.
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

# Print the target directory from the state file $1. Return 2 for an empty file and 1 without target=.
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
  # A synced directory that is missing from the sandbox is uploaded here, and then the sandbox isn't replaced.
  push
  for c in "${CHECKOUTS[@]}"; do
    IFS=$'\t' read -r plugin id host target <<<"$c"
    in_checkout "$host" "$STATE_DIR/$SANDBOX_NAME.$plugin-$id.env" "$target" push
  done
  run_hook push_all_post
}

pull_all() {
  local st dir target rc status=0
  # Create WORK in the parent, so that the subshells of extra checkouts don't leak their own scratch directories.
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

# Print the state files of the extra checkouts that the directory $1 hosts.
checkout_holders() {
  local st
  for st in "$STATE_DIR"/*.env; do
    [[ -f "$st" ]] || continue
    [[ "${st##*/}" =~ ^${SANDBOX_NAME_PATTERN}\.[a-z][a-z0-9-]*-[A-Za-z0-9][A-Za-z0-9-]*\.env$ ]] || continue
    [[ "$(state dir "$st")" == "$1" ]] || continue
    printf '%s\n' "$st"
  done
}

# Print the phase of the sandbox, or nothing when reading it fails.
sandbox_phase() { sandbox_info 2>/dev/null | awk '/Phase:/{print $NF; exit}'; }

# Pull the checkout in $2 from the sandbox of state file $1 and leave that sandbox unchanged. Run in a subshell.
pull_holder() (
  local st=$1 dir=$2 rc=0 phase=""
  # Without a push into it, the sandbox can't have work that the host doesn't have.
  [[ -n "$(state base_tree "$st")" ]] || exit 0
  SANDBOX_NAME="${st##*/}"
  SANDBOX_NAME="${SANDBOX_NAME%%.*}"
  # pull names TOP in its messages. Set it to the project of the sandbox.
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
  # Stop the sandbox again when this pull started it.
  [[ -n "$phase" && "$phase" != Ready && "$(sandbox_phase)" == Ready ]] && stop_sandbox
  ((rc == 0)) || holder_fail
)

holder_fail() {
  echo "ERROR: the checkout was not pulled from ${SANDBOX_NAME}, the sandbox of ${TOP}." \
    "Run 'oshbx pull ${TOP}' there, or 'oshbx discard ${TOP}' to forget that sandbox" >&2
  exit 1
}
