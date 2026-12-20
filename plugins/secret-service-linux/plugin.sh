# shellcheck shell=bash

secret_service_linux_credential() {
  # Without the tool, the setup stops and names the package to install.
  if ! command -v secret-tool >/dev/null; then
    echo "ERROR: secret-tool is not on PATH; install it: the package libsecret-tools on Debian and Ubuntu" >&2
    return 2
  fi
  secret-tool lookup service openshell username "$1" && return 0
  echo "ERROR: missing Secret Service entry openshell/$1 (profile $PROFILE_ID)," \
    "or no Secret Service answers on this host;" \
    "add it with: secret-tool store --label=\"openshell $1\" service openshell username $1" >&2
  return 2
}
