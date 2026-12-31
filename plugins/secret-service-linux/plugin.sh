# shellcheck shell=bash

secret_service_linux_credential() {
  # Without the tool, the setup stops and prints the package to install.
  if ! command -v secret-tool >/dev/null; then
    echo "ERROR: secret-tool is not on PATH; install it: the package libsecret-tools on Debian and Ubuntu" >&2
    return 2
  fi
  local rc=0
  secret-tool lookup service openshell username "$1" && return 0 || rc=$?
  # Status 1 alone means the entry isn't there. Anything else means the service didn't answer.
  echo "ERROR: missing Secret Service entry openshell/$1 (profile $PROFILE_ID)," \
    "add it with: secret-tool store --label=\"openshell $1\" service openshell username $1" >&2
  ((rc == 1)) && return 1
  echo "ERROR: the Secret Service didn't answer, or secret-tool stopped with ${rc}" >&2
  return 2
}
