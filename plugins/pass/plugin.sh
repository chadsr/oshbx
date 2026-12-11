# shellcheck shell=bash

pass_secret() {
  # Check .gpg existence first so missing entries fail without triggering GPG decryption.
  if [[ ! -f "${PASSWORD_STORE_DIR:-$HOME/.password-store}/openshell/$1.gpg" ]]; then
    echo "ERROR: missing pass entry openshell/$1 (profile $PROFILE_ID); add it with: pass insert openshell/$1" >&2
    return 2
  fi
  pass show "openshell/$1" || {
    echo "ERROR: pass cannot show openshell/$1" >&2
    return 2
  }
}
