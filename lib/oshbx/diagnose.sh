# shellcheck shell=bash

link() {
  local name=$1 remedy=$2
  shift 2
  if "$@" >/dev/null 2>&1; then
    printf 'ok    %s\n' "$name"
  else
    printf 'FAIL  %s: %s\n' "$name" "$remedy"
    return 1
  fi
}

# Print the compute driver that the gateway runs, or nothing when it doesn't say.
gateway_driver() {
  local info
  info="$(osx gateway info -o json 2>/dev/null)" || return 0
  jq -r '[(.compute_drivers // [])[] | .name | strings] | select(length == 1) | .[0]' <<<"$info" 2>/dev/null || :
}

# Print why the gateway and the plugin that is on don't go together, with the fix.
gateway_driver_mismatch() {
  local dir="${OSHBX_DIR[$OSHBX_DRIVER]#"$OSHBX_CFG/"}"
  dir="${dir#"$OSHBX_ROOT/"}"
  echo "the gateway runs $1, and ${dir} is for ${COMPUTE_DRIVER}:" \
    "set compute_driver = \"${COMPUTE_DRIVER}\" in gateway.toml, or switch plugins" \
    "(run 'oshbx plugins disable ${OSHBX_DRIVER}', then 'oshbx plugins enable $(driver_hint)')"
}

# Return 0 when a profile that is on has a credential that isn't optional.
credential_needed() {
  local profile var
  for profile in "${PROFILE_FILES[@]}"; do
    while IFS= read -r var; do
      [[ -n "$var" ]] && ! profile_optional "$profile" "$var" && return 0
    done < <(profile_vars "$profile")
  done
  return 1
}

diagnose() {
  local profile id got e plugin src var
  DIAG_FAILED=0
  # Skip profiles() here. Diagnose then continues to report all failures.
  profile_files
  link "openshell CLI" "install the OpenShell CLI (the README of oshbx names what it needs on the host)" \
    command -v openshell || DIAG_FAILED=1
  local gateway="is the gateway running? systemctl --user status openshell-gateway, or brew services list on macOS"
  link "the OpenShell gateway" "$gateway" osx sandbox list -o json || DIAG_FAILED=1
  if ((${#PROFILE_FILES[@]} == 0)); then
    echo "FAIL  profiles: none in ${PROFILES_DIR} and no plugin that is on brings one: $(profile_hint)"
    DIAG_FAILED=1
  elif profiles_current; then
    echo "ok    profiles, as last set up"
  else
    echo "FAIL  profiles: changed or new since the last setup ($(profiles_stale | paste -sd' ' -)): run 'oshbx setup'"
    DIAG_FAILED=1
  fi
  for profile in "${PROFILE_FILES[@]}"; do
    id="$(profile_id "$profile")"
    link "provider ${id}" "run 'oshbx setup'" osx provider get "$id" || DIAG_FAILED=1
  done
  local -a harnesses=()
  mapfile -t harnesses < <(plugins_of harness)
  if ((${#harnesses[@]} == 0)); then
    echo "FAIL  harness: $(none_on harness)"
    DIAG_FAILED=1
  elif got="$(pick harness 2>&1)"; then
    echo "ok    harness: ${got}"
  else
    echo "FAIL  harness: ${got#ERROR: }"
    DIAG_FAILED=1
  fi
  # Make the picks that a session makes, in the same way as a session.
  if got="$(pick credential 2>&1)"; then
    echo "ok    credential plugin: ${got}"
  elif credential_needed; then
    echo "FAIL  credential: ${got#ERROR: }"
    DIAG_FAILED=1
  else
    echo "ok    credential: none is on, and no profile that is on needs one"
  fi
  if [[ -n "$CFG_FROM" ]]; then
    echo "ok    sandbox source: from ${CFG_FROM}"
  elif [[ -n "$CFG_TEMPLATE" ]]; then
    echo "ok    sandbox source: template ${CFG_TEMPLATE}"
  elif ! driver_has driver_image_build; then
    echo "FAIL  driver: no compute driver plugin is on and config sets neither from= nor template=;" \
      "run 'oshbx plugins enable docker', or set from= or template= in ${OSHBX_CFG}/config"
    DIAG_FAILED=1
  fi
  # A copy line whose source isn't on this machine: the agent runs without it, and that is no failure.
  for e in "${OSHBX_COPY[@]}"; do
    IFS=$'\t' read -r plugin src _ <<<"$e"
    [[ -d "$src" ]] || echo "note  ${plugin}: no ${src/#$HOME/\~} on this machine, the agent runs without it"
  done
  if [[ -n "${COMPUTE_DRIVER:-}" ]]; then
    got="$(gateway_driver)"
    if [[ -z "$got" ]]; then
      echo "ok    compute driver of the gateway: not checked, the gateway does not say which one it runs"
    elif [[ "$got" == "$COMPUTE_DRIVER" ]]; then
      echo "ok    compute driver of the gateway: $got"
    else
      echo "FAIL  compute driver of the gateway: $(gateway_driver_mismatch "$got")"
      DIAG_FAILED=1
    fi
  fi
  # Show the policy as a session assembles it. The assembly runs in a subshell, and its die doesn't stop the checks.
  work_dir
  if got="$(resolve_base && assemble_policy 2>&1)"; then
    echo "ok    sandbox policy"
  else
    printf 'FAIL  sandbox policy\n%s\n' "$got"
    DIAG_FAILED=1
  fi
  run_hook diagnose
  plugin_phase - OSHBX_DIAGNOSE:diagnose_url
  ((DIAG_FAILED == 0)) || echo "a check failed: fix it, then run oshbx diagnose again"
}

# Check a diagnose URL line of a conf: the URL must answer an HTTP request.
diagnose_url() {
  local url=${1%%$'\t'*} text=${1#*$'\t'}
  link "$OSHBX_PLUGIN" "${text}; or run 'oshbx plugins disable ${OSHBX_PLUGIN}' to turn the plugin off" \
    curl -fsS -o /dev/null --max-time 5 "$url" || DIAG_FAILED=1
}
