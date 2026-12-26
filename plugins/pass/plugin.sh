# shellcheck shell=bash

pass_credential() {
  # Check for the file first: a missing entry then fails without a GPG decryption.
  if [[ ! -f "${PASSWORD_STORE_DIR:-$HOME/.password-store}/openshell/$1.gpg" ]]; then
    echo "ERROR: missing pass entry openshell/$1 (profile $PROFILE_ID); add it with: pass insert openshell/$1" >&2
    return 1
  fi
  pass show "openshell/$1" || {
    echo "ERROR: pass cannot show openshell/$1" >&2
    return 2
  }
}
