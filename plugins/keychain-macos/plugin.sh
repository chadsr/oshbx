# shellcheck shell=bash

keychain_macos_secret() {
  # Without the tool, the credential goes to the next plugin.
  command -v security >/dev/null || return 1
  local rc=0
  security find-generic-password -s openshell -a "$1" -w || rc=$?
  # 44: the keychain has no such entry.
  if ((rc == 44)); then
    echo "ERROR: missing keychain entry openshell/$1 (profile $PROFILE_ID);" \
      "add it with: security add-generic-password -U -s openshell -a $1 -w" >&2
    return 2
  fi
  ((rc == 0)) && return 0
  echo "ERROR: the keychain can't show openshell/$1" >&2
  return 2
}
