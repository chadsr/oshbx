# shellcheck shell=bash
profile_id() { awk '/^id:/{print $2; exit}' "$1" | tr -d "'\""; }
# Print the env_vars of profile $1, from an inline [A, B] list or a block list.
profile_vars() {
  awk '
    function out(s) { gsub(/["\047 \t]/, "", s); if (s != "") print s }
    match($0, /env_vars:[ \t]*/) {
      s = substr($0, RSTART + RLENGTH)
      block = 1
      if (s ~ /^\[/) {
        sub(/\].*/, "", s)
        n = split(substr(s, 2), A, ",")
        for (i = 1; i <= n; i++) out(A[i])
        block = 0
      }
      next
    }
    block && /^[ \t]*-/ {
      s = $0
      sub(/^[ \t]*-[ \t]*/, "", s)
      out(s)
      next
    }
    block && /^[ \t]*$/ { next }
    { block = 0 }
  ' "$1"
}

# Return 0 when the credential $2 in the profile $1 has `required: false`.
profile_optional() {
  awk -v v="$2" '
    function out(s) { gsub(/["\047 \t]/, "", s); return s }
    function flush() {
      if (has && req == "false") found = 1
      has = 0
      req = ""
    }
    /^[ \t]*$/ || /^[ \t]*#/ { next }
    !inside { inside = $0 ~ /^credentials:/; next }
    {
      match($0, /^[ \t]*/)
      part = $0
      sub(/[ \t]#.*$/, "", part)
      if ($0 ~ /^[ \t]*-/ && (!in_entry || RLENGTH <= n)) {
        flush()
        in_entry = 1
        n = RLENGTH
        block = 0
        sub(/^[ \t]*-[ \t]*/, "", part)
      } else if (!in_entry || RLENGTH <= n) {
        flush()
        inside = in_entry = 0
        next
      }
      if (block && $0 ~ /^[ \t]*- /) {
        sub(/^[ \t]*-[ \t]*/, "", part)
        if (out(part) == v) has = 1
        next
      }
      block = 0
      if (match(part, /env_vars:[ \t]*/)) {
        s = substr(part, RSTART + RLENGTH)
        if (s ~ /^\[/) {
          sub(/\].*/, "", s)
          m = split(substr(s, 2), A, ",")
          for (j = 1; j <= m; j++) if (out(A[j]) == v) has = 1
        } else block = 1
      }
      if (match(part, /required:[ \t]*/)) req = out(substr(part, RSTART + RLENGTH))
    }
    END { flush(); exit !found }
  ' "$1"
}

# Fill PROFILE_FILES with the *.yaml files of the profiles folder, sorted, and then the profile of each enabled plugin.
profile_files() {
  local name profile
  PROFILE_FILES=()
  mapfile -t PROFILE_FILES < <(find -H "$PROFILES_DIR" -maxdepth 1 -name '*.yaml' 2>/dev/null | sort)
  for name in "${OSHBX_PLUGINS[@]}"; do
    profile="$(plugin_profile_file "$name")"
    [[ -f "$profile" ]] || continue
    PROFILE_FILES+=("$profile")
  done
}

# Print the enabled plugin whose profile is $1, when there is one.
profile_plugin() {
  local name
  for name in "${OSHBX_PLUGINS[@]}"; do
    [[ "$(plugin_profile_file "$name")" != "$1" ]] || {
      echo "$name"; return
    }
  done
}

# Print the plugins that bring a profile and are off, bundled and of the configuration folder, in name order.
profile_plugins_off() {
  local LC_ALL=C d
  for d in "$OSHBX_ROOT/plugins"/* "$OSHBX_CFG/plugins"/*; do
    [[ -f "$d/profile.yaml" && "$(plugin_group "$d")" != harness ]] || continue
    is_on "${d##*/}" || printf '%s\n' "${d##*/}"
  done | LC_ALL=C sort -u
}

# Print what to do when there is no profile: turn on a plugin that brings one, or copy a profile.
profile_hint() {
  local first
  # The whole list is read before the first line is taken, so that sort never writes into a closed pipe.
  first="$(profile_plugins_off)"
  first="${first%%$'\n'*}"
  if [[ -n "$first" ]]; then
    echo "run 'oshbx plugins enable ${first}', which brings one"
  else echo "copy a profile into ${PROFILES_DIR}"; fi
}

# Print the profiles that changed or arrived since the last setup by their id, and those that are gone by their path.
profiles_stale() {
  local profile id sum file stamp="$STATE_DIR/profiles.sha256"
  while read -r sum file; do
    [[ -n "$file" ]] || continue
    if [[ -f "$file" && "$(sha256sum -- "$file" | cut -d' ' -f1)" == "$sum" ]]; then continue; fi
    if [[ -f "$file" ]]; then
      id="$(profile_id "$file")"
      echo "${id:-${file##*/}}"
    else echo "$file"; fi
  done <"$stamp"
  for profile in "${PROFILE_FILES[@]}"; do
    grep -q -F -- "  $profile" "$stamp" 2>/dev/null && continue
    id="$(profile_id "$profile")"
    echo "${id:-${profile##*/}}"
  done
}

profiles() {
  local profile id plugin remedy
  command -v openshell >/dev/null || die "openshell CLI not found (the README of oshbx names what it needs on the host)"
  profile_files
  ((${#PROFILE_FILES[@]} > 0)) || die "no profiles found in ${PROFILES_DIR}: $(profile_hint)"
  local -A first=()
  for profile in "${PROFILE_FILES[@]}"; do
    id="$(profile_id "$profile")"
    [[ -n "$id" ]] || continue
    if [[ -z "${first[$id]+x}" ]]; then
      first[$id]="$profile"
      continue
    fi
    plugin="$(profile_plugin "$profile")"
    [[ -n "$plugin" ]] || plugin="$(profile_plugin "${first[$id]}")"
    remedy="delete a file of the folder"
    [[ -z "$plugin" ]] || remedy+=", or run 'oshbx plugins disable ${plugin}' for the one of a plugin"
    die "two profiles have the id ${id}: ${first[$id]} and ${profile}; ${remedy}"
  done
}

# Check the sums and the count, which catches an added profile. There's no quiet flag, because GNU and busybox differ.
profiles_current() {
  [[ -s "$STATE_DIR/profiles.sha256" ]] && sha256sum -c "$STATE_DIR/profiles.sha256" >/dev/null 2>&1 &&
    (($(wc -l <"$STATE_DIR/profiles.sha256") == ${#PROFILE_FILES[@]}))
}

# Return 0 with the value, 1 when the plugin has none, 2 after the hook's own error and 3 on any other status.
# Each status but 0 prints why first, and a credential line of the conf gives the value before the hook is asked.
credential() {
  local name v rc=0 given="" e file
  local -a lines=()
  for e in "${OSHBX_CREDENTIAL[@]}"; do
    [[ "${e#*$'\t'}" == "$1"$'\t'* ]] || continue
    file=${e##*$'\t'}
    # A file that isn't there or is empty is no value.
    [[ -e "$file" ]] || {
      echo "ERROR: the file of the credential $1, ${file}, isn't there" >&2
      return 1
    }
    { mapfile -t lines <"$file"; } 2>/dev/null ||
      {
        echo "ERROR: the file of the credential $1, ${file}, can't be read" >&2; return 2
      }
    ((${#lines[@]} <= 1)) || given="more than one line"
    [[ -z "$given" ]] || {
      echo "ERROR: the file of the credential $1, ${file}, gives ${given}: a credential is one line" \
        "that isn't empty" >&2
      return 2
    }
    [[ -n "${lines[0]-}" ]] || {
      echo "ERROR: the file of the credential $1, ${file}, is empty" >&2
      return 1
    }
    printf '%s\n' "${lines[0]}"
    return 0
  done
  if ! name="$(pick credential 2>&1)"; then
    echo "ERROR: ${name#ERROR: }" >&2
    return 1
  fi
  v="$(capture_hook "$name" credential "$1")" || rc=$?
  case $rc in
  0)
    # pass show prints an entry's notes too, and OpenShell would store them as the key.
    [[ -n "$v" ]] || given="an empty value"
    [[ "$v" != *$'\n'* ]] || given="more than one line"
    [[ -z "$given" ]] || {
      echo "ERROR: the credential hook of plugin ${name} gave ${given} for $1: a credential is one line" \
        "that isn't empty" >&2
      return 2
    }
    printf '%s\n' "$v"
    return 0
    ;;
  1)
    # The message and the hint are one string, because the hint starts with a comma and echo joins its
    # arguments with blanks.
    msg="ERROR: the plugin ${name} gives no $1 for profile ${PROFILE_ID}: store it where ${name} reads it"
    msg+="$(credential_other_hint)"
    echo "$msg" >&2
    return 1
    ;;
  2)
    echo "ERROR: the plugin ${name} can't read $1 for profile ${PROFILE_ID}: do what it printed above, then run" \
      "'oshbx setup' again" >&2
    return 2
    ;;
  *)
    echo "ERROR: the credential hook of plugin ${name} stopped with ${rc} on $1 for profile ${PROFILE_ID}" >&2
    return 3
    ;;
  esac
}

# Print how to switch to another credential plugin that is off.
credential_other_hint() {
  local other
  # The whole list is read before the first line is taken, so that sort never writes into a closed pipe.
  other="$(for d in "$OSHBX_ROOT/plugins"/* "$OSHBX_CFG/plugins"/*; do
    [[ "$(plugin_group "$d")" == credential ]] || continue
    is_on "${d##*/}" || echo "${d##*/}"
  done | LC_ALL=C sort -u)"
  other="${other%%$'\n'*}"
  [[ -n "$other" ]] || return 0
  local hint=", or turn on another credential plugin and make it the default: 'oshbx plugins enable ${other}',"
  hint+=" then 'oshbx plugins credential default ${other}'"
  printf '%s' "$hint"
}

setup() {
  local profile id rv var val out name rc
  local -a vars=() create_env=() create_args=()
  work_dir
  # Clear the stamp first, so that a partial setup never looks current.
  rm -f -- "$STATE_DIR/profiles.sha256"
  # Run before the providers. Plugins need to set up credentials first.
  run_hook setup_pre
  for profile in "${PROFILE_FILES[@]}"; do
    id="$(profile_id "$profile")"
    [[ -n "$id" ]] || die "no 'id:' line in ${profile}"
    osx profile lint -f "$profile" >/dev/null
    if ! osx profile describe "$id" --global >/dev/null 2>&1; then
      log "profile import: ${id}"
      osx profile import -f "$profile" --global >/dev/null
    else
      # profile update needs the stored resource_version: add it to a temporary copy.
      rv="$(osx profile export "$id" --global | sed -n 's/^resource_version: *//p')"
      # BSD sed takes the text of the a command on the next line alone.
      grep -v '^resource_version:' "$profile" | sed "/^id:/a\\
resource_version: ${rv}" >"$WORK/profile.yaml"
      log "profile update: ${id}"
      osx profile update -f "$WORK/profile.yaml" --global "$id" >/dev/null
    fi
    mapfile -t vars < <(profile_vars "$profile")
    create_env=()
    create_args=()
    for var in "${vars[@]}"; do
      PROFILE_ID=$id
      rc=0
      val="$(credential "$var")" || rc=$?
      if ((rc != 0)); then
        # The image reads the variable. The provider gets a dummy in its place.
        ((rc == 1)) && profile_optional "$profile" "$var" || exit 1
        val=oshbx-none
        log "no ${var} for profile ${id}: the credential is optional"
      fi
      create_env+=("$var=${val}")
      create_args+=(--credential "$var")
    done
    # The credential flag reads from the environment, so that secret values never appear in argv.
    if osx provider get "$id" >/dev/null 2>&1; then
      log "provider update: ${id}"
      (
        # Guard the export: a bare `export` prints the entire environment.
        if ((${#create_env[@]})); then export "${create_env[@]}"; fi
        cd / && exec openshell provider update "$id" "${create_args[@]}" </dev/null 7>&- 8>&- 9>&- >/dev/null
      ) || die "provider update ${id} failed"
      # Wait for Ready sandboxes only. Stopped sandboxes apply the updates at their start and would time out.
      while read -r name; do
        if out="$(osx sandbox provider status "$name" "$id" --wait 2>&1)"; then
          log "${id}: applied in ${name}"
        else
          printf '%s\n' "$out" >&2
          echo "WARNING: running sandbox ${name} did not apply the update of ${id}" >&2
        fi
      done < <(sandbox_list | jq -r 'select(.annotations["oshbx-repo"] and .phase == "Ready") | .name')
    else
      log "provider create: ${id}"
      (
        if ((${#create_env[@]})); then export "${create_env[@]}"; fi
        cd / && exec openshell provider create --name "$id" --type "$id" "${create_args[@]}" \
          </dev/null 7>&- 8>&- 9>&- >/dev/null
      )
    fi
  done
  run_hook setup_post
  # Write the stamp last, so that a hook failure still needs a new run of oshbx setup.
  mkdir -p -- "$STATE_DIR"
  sha256sum "${PROFILE_FILES[@]}" >"$STATE_DIR/profiles.sha256"
  log "setup done: a changed profile takes effect when oshbx replaces a sandbox"
}
