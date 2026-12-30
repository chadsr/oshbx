# shellcheck shell=bash
# Directories the plugins persist and cache, saved as archives at a pull and restored into a new sandbox.
# An entry is STATE_DIR/<sandbox>.state<DIR>.tzst for a persisted directory and <DIR>.<platform>.tzst for a
# cache, with its hash in <entry>.hash.

# The host never reads an archive. The sandbox checks it and says what it packed on stderr.

# The platform the sandbox reports, read once per command.
state_platform() {
  [[ -n "$WORK" ]] || work_dir
  [[ -s "$WORK/platform" ]] || rsh platform >"$WORK/platform"
  cat -- "$WORK/platform"
}

# The entry of kind $1 (persist or cache) for the directory $2.
state_entry() {
  if [[ "$1" == cache ]]; then
    printf '%s\n' "$STATE_DIR/$SANDBOX_NAME.state$2.$(state_platform).tzst"
  else printf '%s\n' "$STATE_DIR/$SANDBOX_NAME.state$2.tzst"; fi
}

# Save what the plugins persist and cache to the host, returning 1 and keeping the sandbox when a persisted
# directory fails. With the word `discard` the warnings are one line and quote no command, since the user
# gives up.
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
  # Only the declarations are trusted, not what the sandbox prints.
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
      # Warn instead of saving, which would replace the good copy with nothing.
      [[ ! -f "$entry" ]] || state_held_warn "$dir" "$kind" "$mode"
      continue
      ;;
    esac
    # A directory that didn't change in a file or a link isn't saved again and doesn't get a line.
    [[ "$(cat -- "$entry.hash" 2>/dev/null)" != "$hash" ]] || continue
    state_archive "$dir" "$entry" "$n" "$sockets" "$hash" "${kinds[i]}" "$mode" ||
      { [[ "${kinds[i]}" == cache ]] || rc=1; }
  done
  return "$rc"
}

# Why the sandbox could not pack a directory, when it lacks tar or zstd: the two ways out.
state_why_tar() {
  local dir=$1 kind=$2 plugin missing="" failed=""
  missing="$(sed -n 's/^oshbx: the sandbox has no \(tar\|zstd\),.*/\1/p' "$WORK/sandbox.err" 2>/dev/null | head -n 1)"
  if [[ -z "$missing" ]]; then
    # A tar or zstd that is there and fails says so itself, with its name at the start of a line.
    for failed in tar zstd; do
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
  # Without a directory of a project (prune runs from anywhere), the caller names the way out itself.
  echo "WARNING: what ${SANDBOX_NAME} holds at ${dir:-/} is not saved${why:+ ($why)}: the last copy stays." >&2
  [[ -n "${TOP:-}" ]] || return 0
  echo "Run 'oshbx pull ${TOP}' to try again, 'oshbx discard ${TOP}' to give up what changed since the last copy," \
    "or 'oshbx discard --state ${TOP}' to drop every saved directory of that sandbox too" >&2
}

# A directory that is gone, empty or a link: its archive stays and `oshbx rebuild <dir>` puts it back.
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

# Stream the directory into <entry>.new, check what the sandbox says it packed, and rename the archive into
# place. umask 077: 0600.
state_archive() (
  local dir=$1 entry=$2 n=$3 sockets=$4 hash=$5 kind=$6 mode=$7 packed members bytes
  local line='^oshbx: packed \([0-9]*\) members, \([0-9]*\) bytes$'
  umask 077
  mkdir -p -- "${entry%/*}"
  rm -f -- "$entry.new"
  # The sandbox lists the archive it made, and the host can't.
  # The host takes the archive when the members match the probe less its sockets, and the bytes match the line.
  if ! sx_to "$entry.new" pack "$dir" ||
    ! packed="$(sed -n "s/$line/\1 \2/p" "$WORK/sandbox.err" 2>/dev/null | head -n 1)" ||
    ! read -r members bytes <<<"$packed" ||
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

# Put one saved archive into the new sandbox. The sandbox counts the members before it extracts, and fails
# when the directory ends with fewer entries.

# A cache that fails is dropped with a warning, but a persisted directory that fails removes the sandbox and
# stops oshbx, its archive kept.
state_restore_one() {
  local kind=$1 dir=$2 entry=$3
  # The sandbox never gets a half-written file that a cut-off save left beside the archive.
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
    # An entry saved on another platform is not restored, and nothing is said.
    [[ -f "$entry" ]] || continue
    entries+=("cache"$'\t'"$dir"$'\t'"$entry")
  done
  ((${#entries[@]})) || return 0
  # A fresh sandbox has no /sandbox/.oshbx-sync, and the upload of a file doesn't make it.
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

# Say where oshbx keeps the saved state of $SANDBOX_NAME, when there is some.
state_kept() {
  [[ -d "$STATE_DIR/$SANDBOX_NAME.state" ]] || return 0
  echo "NOTE: the saved state of ${SANDBOX_NAME} stays in $STATE_DIR/$SANDBOX_NAME.state:" \
    "oshbx prune --state removes it${TOP:+, or oshbx discard --state ${TOP}}" >&2
}
