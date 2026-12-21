#!/bin/sh
# Installs the Claude Code binary that runs on the base. The stage of package contains all four packages.
case "$(uname -m)" in
aarch64 | arm64) set -- arm64 x64 ;;
*) set -- x64 arm64 ;;
esac
for arch; do
  for suffix in "" -musl; do
    bin="/usr/local/src/claude-packages/claude-code-linux-$arch$suffix/claude"
    if "$bin" --version >/dev/null 2>&1; then
      exec install -m 755 "$bin" /usr/local/bin/claude
    fi
  done
done
base="$(. /etc/os-release && echo "$ID $VERSION_ID")"
echo "ERROR: the layer of the claude agent has no binary for this base: $base." \
  "Claude Code is published for x86_64 and aarch64 Linux with glibc or musl" >&2
exit 1
