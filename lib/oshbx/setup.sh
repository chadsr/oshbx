# shellcheck shell=bash
profile_id() { awk '/^id:/{print $2; exit}' "$1" | tr -d "'\""; }
# Extract env_vars entries from either inline [A, B] or block YAML lists.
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

# The *.yaml of the folder, sorted, then the profile.yaml of each enabled plugin.
profile_files() {
  local name
  PROFILE_FILES=()
  mapfile -t PROFILE_FILES < <(find -H "$PROFILES_DIR" -maxdepth 1 -name '*.yaml' 2>/dev/null | sort)
  for name in "${OSHBX_PLUGINS[@]}"; do
    [[ -f "${OSHBX_DIR[$name]}/profile.yaml" ]] || continue
    PROFILE_FILES+=("${OSHBX_DIR[$name]}/profile.yaml")
  done
}

# The plugin whose profile.yaml matches FILE, if any.
profile_plugin() {
  local name
  for name in "${OSHBX_PLUGINS[@]}"; do
    [[ "${OSHBX_DIR[$name]}/profile.yaml" != "$1" ]] || {
      echo "$name"; return
    }
  done
}

profiles() {
  local profile id plugin remedy
  command -v openshell >/dev/null || die "openshell CLI not found (the README of oshbx names what it needs on the host)"
  profile_files
  ((${#PROFILE_FILES[@]} > 0)) || die "no profiles found in ${PROFILES_DIR}: turn on a plugin that brings one" \
    "with 'oshbx plugins enable <provider>', or copy a profile there"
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

# Verify both checksums and file count to catch newly added profiles.
# -c with the output dropped: GNU's status flag and busybox's -s differ.
profiles_current() {
  [[ -s "$STATE_DIR/profiles.sha256" ]] && sha256sum -c "$STATE_DIR/profiles.sha256" >/dev/null 2>&1 &&
    (($(wc -l <"$STATE_DIR/profiles.sha256") == ${#PROFILE_FILES[@]}))
}

# Return codes 0 found, 1 unhandled by any hook, 2 a hook printed an error, 3 unexpected hook failure.
secret() {
  local name v rc=0 given=""
  for name in "${OSHBX_AGENTS[@]}" "${OSHBX_PLUGINS[@]}"; do
    [[ "$(type -t "${name//-/_}_secret")" == function ]] || continue
    v="$(capture_hook "$name" secret "$1")" || rc=$?
    case $rc in
    0)
      # pass show prints the notes of an entry too, and OpenShell would store them as the key.
      [[ -n "$v" ]] || given="an empty value"
      [[ "$v" != *$'\n'* ]] || given="more than one line"
      [[ -z "$given" ]] || {
        echo "ERROR: the secret hook of plugin ${name} gave ${given} for $1: a credential is one line" \
          "that isn't empty" >&2
        return 2
      }
      printf '%s\n' "$v"
      return 0
      ;;
    1) rc=0 ;;
    2) return 2 ;;
    *)
      echo "ERROR: the secret hook of plugin ${name} stopped with ${rc} on $1" >&2
      return 3
      ;;
    esac
  done
  return 1
}

setup() {
  local profile id rv var val out name rc
  local -a vars=() create_env=() create_args=()
  work_dir
  # Clear stamp upfront so a partial setup never looks current.
  rm -f -- "$STATE_DIR/profiles.sha256"
  # Run before providers so plugins can provision credentials first.
  run_hook setup_pre
  for profile in "${PROFILE_FILES[@]}"; do
    id="$(profile_id "$profile")"
    [[ -n "$id" ]] || die "no 'id:' line in ${profile}"
    osx profile lint -f "$profile" >/dev/null
    if ! osx profile describe "$id" --global >/dev/null 2>&1; then
      log "profile import: ${id}"
      osx profile import -f "$profile" --global >/dev/null
    else
      # update requires the stored resource_version, injected into a temp copy.
      rv="$(osx profile export "$id" --global | sed -n 's/^resource_version: *//p')"
      # The a command of BSD sed takes its text on the next line alone.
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
      val="$(secret "$var")" || rc=$?
      ((rc == 0 || rc == 1)) || exit 1
      ((rc == 0)) || die "no plugin gives ${var} for profile ${PROFILE_ID}: install a plugin that does, or write one"
      create_env+=("$var=${val}")
      create_args+=(--credential "$var")
    done
    # The credential flag reads from the environment so secret values never appear in argv.
    if osx provider get "$id" >/dev/null 2>&1; then
      log "provider update: ${id}"
      (
        # Guard export because bare `export` prints the entire environment.
        if ((${#create_env[@]})); then export "${create_env[@]}"; fi
        cd / && exec openshell provider update "$id" "${create_args[@]}" </dev/null 7>&- 8>&- 9>&- >/dev/null
      ) || die "provider update ${id} failed"
      # Wait on Ready sandboxes alone. Stopped ones apply updates on start and would time out.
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
  # Write stamp last so hook failures still require re-running oshbx setup.
  mkdir -p -- "$STATE_DIR"
  sha256sum "${PROFILE_FILES[@]}" >"$STATE_DIR/profiles.sha256"
  log "setup done: a changed profile takes effect when oshbx replaces a sandbox"
}
