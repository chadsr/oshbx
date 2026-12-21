# shellcheck shell=bash
# Plugin directories to persist: saved to the state home at a pull, restored into a new sandbox.

# Save the persisted directories to the host. A failure returns 1, so the sandbox is kept.
state_save() {
  local i kind n dir copy probed rc=0
  local -a lines=()
  ((${#OSHBX_PERSIST[@]})) || return 0
  probed="$(rsh persisted "${OSHBX_PERSIST[@]}")" || {
    echo "WARNING: cannot read what the plugins persist in ${SANDBOX_NAME}, so its state is not saved" >&2
    return 1
  }
  mapfile -t lines <<<"$probed"
  if ((${#lines[@]} != ${#OSHBX_PERSIST[@]})); then
    echo "WARNING: ${SANDBOX_NAME} did not answer for every directory the plugins persist," \
      "so its state is not saved" >&2
    return 1
  fi
  # Only the declarations are trusted, not what the sandbox prints.
  for i in "${!OSHBX_PERSIST[@]}"; do
    dir="${OSHBX_PERSIST[i]}"
    read -r kind n <<<"${lines[i]}"
    copy="$STATE_DIR/$SANDBOX_NAME.state$dir"
    if [[ "$kind" == dir && "$n" != 0 ]]; then
      state_copy "$dir" "$copy" || rc=1
    elif [[ -d "$copy" ]]; then
      # Warn instead of downloading, which would replace the good copy with nothing.
      [[ "$kind" != dir ]] || kind=empty
      [[ "$kind" != link ]] || kind="a link"
      echo "WARNING: ${SANDBOX_NAME}:${dir} is ${kind}, so its saved copy stays as it is:" \
        "run 'oshbx rebuild ${TOP}' to put the copy into the sandbox again" >&2
    fi
  done
  return "$rc"
}

# Download $1 to $2. A failure leaves the last copy whole. Agent logins: 0600 files, 0700 dirs.
state_copy() (
  local dir=$1 copy=$2 new="$2.new" old="$2.old" links=0 rc=0
  rm -rf -- "$new" "$old"
  umask 077
  # BSD wc pads its counts with blanks.
  {
    mkdir -p -- "${new%/*}" && down "$dir" "$new" &&
      links="$(find "$new" -type l | wc -l | tr -d ' ')" &&
      find "$new" ! -type f ! -type d -delete 2>/dev/null &&
      find "$new" -type d -exec chmod 700 {} + &&
      find "$new" -type f -exec chmod 600 {} + &&
      { [[ ! -d "$copy" ]] || mv -- "$copy" "$old"; } &&
      { mv -- "$new" "$copy" || {
        [[ ! -d "$old" ]] || mv -- "$old" "$copy"
        false
      }; } &&
      rm -rf -- "$old"
  } || rc=1
  ((rc == 0)) || echo "WARNING: the state of ${SANDBOX_NAME} at ${dir} is not saved: the last copy stays" >&2
  case "$links" in
  0) ;;
  1) echo "WARNING: ${SANDBOX_NAME}:${dir}: 1 link is not saved" >&2 ;;
  *) echo "WARNING: ${SANDBOX_NAME}:${dir}: ${links} links are not saved" >&2 ;;
  esac
  exit "$rc"
)

# Restore the saved copies into the new sandbox, or remove it when one arrives incomplete.
state_restore() {
  local dir copy here
  for dir in "${OSHBX_PERSIST[@]}"; do
    copy="$STATE_DIR/$SANDBOX_NAME.state$dir"
    [[ -d "$copy" ]] || continue
    here=""
    sx -- mkdir -p -- "${dir%/*}" && up "$copy" "${dir%/*}" --no-git-ignore && here="$(rsh persisted "$dir")"
    if [[ "$here" != "dir $(find "$copy" -type f | wc -l | tr -d ' ')" ]]; then
      create_cut
      # shellcheck disable=SC2034  # read by the EXIT trap of the command
      GONE=sandbox
      die "the saved state at ${dir} did not arrive whole in ${SANDBOX_NAME}. The sandbox is removed and the copy" \
        "stays: the next oshbx creates the sandbox and tries again"
    fi
  done
}

# Remove the saved state of $SANDBOX_NAME. Only oshbx prune with its state flag runs it.
state_forget() {
  [[ -d "$STATE_DIR/$SANDBOX_NAME.state" ]] || return 0
  rm -rf -- "$STATE_DIR/$SANDBOX_NAME.state" &&
    log "removed the saved state of ${SANDBOX_NAME}: $STATE_DIR/$SANDBOX_NAME.state"
}

# Say where oshbx keeps the saved state of $SANDBOX_NAME, when there is one.
state_kept() {
  [[ -d "$STATE_DIR/$SANDBOX_NAME.state" ]] || return 0
  echo "NOTE: the saved state of ${SANDBOX_NAME} stays in $STATE_DIR/$SANDBOX_NAME.state:" \
    "oshbx prune --state removes it" >&2
}
