# shellcheck shell=bash
# At a pull, oshbx saves the directories that the plugins persist and cache as archives for the next sandbox.
# An entry is STATE_DIR/<sandbox>.state<DIR>.tzst, or <DIR>.<platform>.tzst for a cache, with its hash in <entry>.hash.

# The host cannot read an archive. The sandbox checks it and prints `<members> <bytes>` before it on stdout.

# Print the platform the sandbox reports. Read it once per command.
state_platform() {
  [[ -n "$WORK" ]] || work_dir
  [[ -s "$WORK/platform" ]] || rsh platform >"$WORK/platform"
  cat -- "$WORK/platform"
}

# Print the entry of kind $1 (persist or cache) for the directory $2.
state_entry() {
  if [[ "$1" == cache ]]; then
    printf '%s\n' "$STATE_DIR/$SANDBOX_NAME.state$2.$(state_platform).tzst"
  else printf '%s\n' "$STATE_DIR/$SANDBOX_NAME.state$2.tzst"; fi
}

# Save the persisted and cached directories to the host, or return 1 if a persisted directory fails: the sandbox stays.
# With `discard`, the warning is one line without a command, because the user gives up.
state_save() {
  local mode=${1:-} probed
  local -a dirs=("${OSHBX_PERSIST[@]}") kinds=() lines=()
  local dir kind i n sockets hash entry rc=0
  for dir in "${OSHBX_PERSIST[@]}"; do kinds+=(persist); done
  for dir in "${OSHBX_CACHE[@]}"; do
    dirs+=("$dir")
    kinds+=(cache)
  done
  ((${#dirs[@]})) || return 0
  # Only the declarations of the host are trusted. oshbx doesn't count what the sandbox prints.
  if ! probed="$(rsh probe "${dirs[@]}")" || [[ "$(wc -l <<<"$probed" | tr -d '[:space:]')" != "${#dirs[@]}" ]]; then
    state_save_warn "" persist "$mode" "${SANDBOX_NAME} did not answer for every directory the plugins persist"
    return 1
  fi
  mapfile -t lines <<<"$probed"
  for i in "${!dirs[@]}"; do
    read -r kind n sockets hash <<<"${lines[i]}"
    dir=${dirs[i]}
    if ! entry="$(state_entry "${kinds[i]}" "$dir")"; then
      [[ "${kinds[i]}" == cache ]] || rc=1
      continue
    fi
    case "$kind" in
    dir) ;;
    *)
      # Don't save here, because that would replace the good copy with nothing. Warn instead.
      [[ ! -f "$entry" ]] || state_held_warn "$dir" "$kind" "$mode"
      continue
      ;;
    esac
    # Skip a directory whose files and links didn't change. oshbx doesn't save it again or log it.
    [[ "$(cat -- "$entry.hash" 2>/dev/null)" != "$hash" ]] || continue
    state_archive "$dir" "$entry" "$n" "$sockets" "$hash" "${kinds[i]}" "$mode" ||
      { [[ "${kinds[i]}" == cache ]] || rc=1; }
  done
  return "$rc"
}

# Print why the sandbox couldn't pack a directory when it lacks tar or zstd, and the two remedies.
state_why_tar() {
  local dir=$1 kind=$2 plugin missing="" failed=""
  missing="$(sed -n 's/^oshbx: the sandbox has no \(tar\|zstd\),.*/\1/p' "$WORK/sandbox.err" 2>/dev/null | head -n 1)"
  if [[ -z "$missing" ]]; then
    # A tar or zstd that is installed and fails prints its own error, which starts with its name.
    # Test zstd first, because when it fails, tar also reports the closed pipe.
    for failed in zstd tar; do
      grep -q "^${failed}: " "$WORK/sandbox.err" 2>/dev/null && break
      failed=""
    done
    missing=$failed
    [[ -n "$missing" ]] || return 0
  fi
  if [[ "$kind" == cache ]]; then plugin="${OSHBX_CACHE_BY[$dir]-}"; else plugin="${OSHBX_PERSIST_BY[$dir]-}"; fi
  local why="the sandbox has no working ${missing}: add it to the image of the sandbox, or end what the plugin"
  printf '%s %s keeps with a drop-in holding %s alone (%s.d/10-no-%s.conf)' "$why" "$plugin" "$kind" "$plugin" "$kind"
}

state_save_warn() {
  local dir=$1 kind=$2 mode=$3 why=${4:-}
  if [[ "$kind" == cache ]]; then
    echo "WARNING: the cache of ${SANDBOX_NAME} at ${dir} is not saved${why:+ ($why)}: the last copy stays" >&2
    return 0
  fi
  if [[ "$mode" == discard ]]; then
    echo "WARNING: what ${SANDBOX_NAME} holds at ${dir:-/} is not saved${why:+ ($why)}: the last copy stays" >&2
    return 0
  fi
  # prune runs from any directory and has no TOP. Its caller prints the hint itself.
  echo "WARNING: what ${SANDBOX_NAME} holds at ${dir:-/} is not saved${why:+ ($why)}: the last copy stays." >&2
  [[ -n "${TOP:-}" ]] || return 0
  echo "Run 'oshbx pull ${TOP}' to try again, 'oshbx discard ${TOP}' to give up what changed since the last copy," \
    "or 'oshbx discard --state ${TOP}' to drop every saved directory of that sandbox too" >&2
}

# Warn about a directory that is gone, empty or a link. Its archive stays, and `oshbx rebuild <dir>` restores it.
state_held_warn() {
  local dir=$1 kind=$2 mode=$3
  [[ "$kind" != link ]] || kind="a link"
  if [[ "$mode" == discard ]]; then
    echo "WARNING: ${SANDBOX_NAME}:${dir} is ${kind}: the last copy stays" >&2
  else
    echo "WARNING: ${SANDBOX_NAME}:${dir} is ${kind}, so its saved copy stays as it is" >&2
    [[ -z "${TOP:-}" ]] || echo "run 'oshbx rebuild ${TOP}' to put the copy into the sandbox again" >&2
  fi
}

# Stream the directory into <entry>.new, check the count that the sandbox prints, and rename the archive into place.
# umask 077 makes the mode 0600.
state_archive() (
  local dir=$1 entry=$2 n=$3 sockets=$4 hash=$5 kind=$6 mode=$7 members bytes
  umask 077
  mkdir -p -- "${entry%/*}"
  rm -f -- "$entry.new"
  # Only the sandbox can list the archive. Keep it only if the printed count equals the probe count without the sockets,
  # and the size equals the byte count.
  if ! sx_to "$entry.new" pack "$dir" ||
    ! read -r members bytes <"$WORK/packed" ||
    [[ "$members" != "$((n - sockets))" || "$bytes" != "$(wc -c <"$entry.new" | tr -d '[:space:]')" ]]; then
    rm -f -- "$entry.new"
    state_save_warn "$dir" "$kind" "$mode" "$(state_why_tar "$dir" "$kind")"
    exit 1
  fi
  if ! { mv -f -- "$entry.new" "$entry" && printf '%s\n' "$hash" >"$entry.hash"; }; then
    state_save_warn "$dir" "$kind" "$mode" "cannot write ${entry}"
    exit 1
  fi
  note=""
  ((sockets == 0)) || note=", $sockets socket$([[ "$sockets" == 1 ]] || printf s) left out"
  log "saved ${SANDBOX_NAME}:${dir} to ${entry} ($(du -h -- "$entry" | cut -f1))${note}"
)

# Put one saved archive into the new sandbox. A cache that fails is dropped with a warning, but a persisted directory
# that fails removes the sandbox, stops oshbx and keeps its archive.
state_restore_one() {
  local kind=$1 dir=$2 entry=$3
  # A save that was cut off can leave a half-written .new file. Remove it before the sandbox gets it.
  rm -f -- "$entry.new"
  if ! up "$entry" /sandbox/.oshbx-sync --no-git-ignore ||
    ! rsh unpack "/sandbox/.oshbx-sync/${entry##*/}" "$dir"; then
    state_restore_failed "$kind" "$dir" "$entry"
  fi
}

state_restore_failed() {
  local kind=$1 dir=$2 entry=$3
  if [[ "$kind" == cache ]]; then
    rm -f -- "$entry" "$entry.hash"
    echo "WARNING: the cache of ${SANDBOX_NAME} at ${dir} did not arrive in the new sandbox, which starts" \
      "without it: what the sandbox said is above" >&2
    return 0
  fi
  create_cut
  # shellcheck disable=SC2034  # read by the EXIT trap of the command
  GONE=sandbox
  die "the saved state at ${dir} did not arrive whole in ${SANDBOX_NAME}. The sandbox is removed and the archive" \
    "stays at ${entry}, and the next oshbx tries again. Remove that file to start without ${dir}, or run" \
    "'oshbx discard --state ${TOP}' to start without every saved directory of this sandbox"
}

# Restore the saved archives into the new sandbox, or remove it when one arrives incomplete.
state_restore() {
  local kind dir entry
  local -a entries=()
  ((${#OSHBX_PERSIST[@]} + ${#OSHBX_CACHE[@]})) || return 0
  [[ -n "$WORK" ]] || work_dir
  for dir in "${OSHBX_PERSIST[@]}"; do
    entry="$(state_entry persist "$dir")"
    [[ -f "$entry" ]] || continue
    entries+=("persist"$'\t'"$dir"$'\t'"$entry")
  done
  for dir in "${OSHBX_CACHE[@]}"; do
    if ! entry="$(state_entry cache "$dir")"; then
      echo "WARNING: ${SANDBOX_NAME}: the platform of the sandbox is not read, so its caches are not restored" >&2
      break
    fi
    # An entry from another platform has a different file name, so it is not found or restored. oshbx says nothing.
    [[ -f "$entry" ]] || continue
    entries+=("cache"$'\t'"$dir"$'\t'"$entry")
  done
  ((${#entries[@]})) || return 0
  # A fresh sandbox has no /sandbox/.oshbx-sync, and the upload of one file doesn't create it.
  sx -- mkdir -p /sandbox/.oshbx-sync
  while IFS=$'\t' read -r kind dir entry; do
    state_restore_one "$kind" "$dir" "$entry"
  done < <(printf '%s\n' "${entries[@]}")
}

# Remove the saved state of $SANDBOX_NAME. prune and discard run it with their state flag.
state_forget() {
  [[ -d "$STATE_DIR/$SANDBOX_NAME.state" ]] || return 0
  rm -rf -- "$STATE_DIR/$SANDBOX_NAME.state" &&
    log "removed the saved state of ${SANDBOX_NAME}: $STATE_DIR/$SANDBOX_NAME.state"
}

# Print where oshbx keeps the saved state of $SANDBOX_NAME, if there is some.
state_kept() {
  [[ -d "$STATE_DIR/$SANDBOX_NAME.state" ]] || return 0
  echo "NOTE: the saved state of ${SANDBOX_NAME} stays in $STATE_DIR/$SANDBOX_NAME.state:" \
    "oshbx prune --state removes it${TOP:+, or oshbx discard --state ${TOP}}" >&2
}
