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

# The compute driver the gateway runs, or nothing when it does not say.
gateway_driver() {
  local info
  info="$(osx gateway info -o json 2>/dev/null)" || return 0
  jq -r '[(.compute_drivers // [])[] | .name | strings] | select(length == 1) | .[0]' <<<"$info" 2>/dev/null || :
}

# Why the gateway and the plugin that is on do not go together, with the fix.
gateway_driver_mismatch() {
  local dir="${OSHBX_DIR[$OSHBX_DRIVER]#"$OSHBX_CFG/"}"
  dir="${dir#"$OSHBX_ROOT/"}"
  echo "the gateway runs $1, and ${dir} is for ${COMPUTE_DRIVER}:" \
    "set compute_driver = \"${COMPUTE_DRIVER}\" in gateway.toml, or switch plugins" \
    "(run 'oshbx plugins disable ${OSHBX_DRIVER}', then 'oshbx plugins enable <plugin>')"
}

diagnose() {
  local profile id got
  DIAG_FAILED=0
  # Bypass profiles() so diagnose keeps reporting all failures.
  profile_files
  link "openshell CLI" "install the OpenShell CLI (the README of oshbx names what it needs on the host)" \
    command -v openshell || DIAG_FAILED=1
  local gateway="is the gateway running? systemctl --user status openshell-gateway, or brew services list on macOS"
  link "the OpenShell gateway" "$gateway" osx sandbox list -o json || DIAG_FAILED=1
  if ((${#PROFILE_FILES[@]} == 0)); then
    echo "FAIL  profiles: none in ${PROFILES_DIR}; turn on a plugin that brings one with" \
      "'oshbx plugins enable <provider>' or copy a profile there, and run 'oshbx setup'"
    DIAG_FAILED=1
  elif profiles_current; then
    echo "ok    profiles, as last set up"
  else
    echo "FAIL  profiles: run 'oshbx setup'"
    DIAG_FAILED=1
  fi
  for profile in "${PROFILE_FILES[@]}"; do
    id="$(profile_id "$profile")"
    link "provider ${id}" "run 'oshbx setup'" osx provider get "$id" || DIAG_FAILED=1
  done
  local -a harnesses=()
  mapfile -t harnesses < <(plugins_of harness)
  if ((${#harnesses[@]} == 0)); then
    echo "FAIL  harness: none is on; run 'oshbx plugins enable <harness>'"
    DIAG_FAILED=1
  else
    echo "ok    harnesses: ${harnesses[*]}"
  fi
  if [[ -n "$CFG_FROM" ]]; then
    echo "ok    sandbox source: from ${CFG_FROM}"
  elif [[ -n "$CFG_TEMPLATE" ]]; then
    echo "ok    sandbox source: template ${CFG_TEMPLATE}"
  elif ! driver_has driver_image_build; then
    echo "FAIL  driver: no compute driver plugin is on and config sets neither from= nor template=;" \
      "run 'oshbx plugins enable <plugin>', or set from= or template= in ${OSHBX_CFG}/config"
    DIAG_FAILED=1
  fi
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
  run_hook diagnose
  ((DIAG_FAILED == 0)) || echo "a link failed: fix it, then run oshbx diagnose again"
}
