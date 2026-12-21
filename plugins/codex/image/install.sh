#!/bin/sh
# Installs the tree of Codex that runs on the base. The stage of package contains the package of the build alone.
case "$(uname -m)" in
aarch64 | arm64) set -- codex-linux-arm64 aarch64-unknown-linux-musl ;;
*) set -- codex-linux-x64 x86_64-unknown-linux-musl ;;
esac
tree="/usr/local/src/codex-packages/$1/vendor/$2"
if [ ! -x "$tree/bin/codex" ]; then
  base="$(. /etc/os-release && echo "$ID $VERSION_ID")"
  echo "ERROR: the layer of the codex plugin has no binary of Codex for this base: $base." \
    "npm ci installed no package of Codex for $(uname -m), so this image can't provide it here." >&2
  exit 1
fi
install -d /usr/local/lib/codex && cp -R "$tree/." /usr/local/lib/codex/
