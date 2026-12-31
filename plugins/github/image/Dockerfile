# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
ARG BASE
FROM ${BASE}
USER root
# hadolint ignore=DL3018
RUN if command -v apk >/dev/null; then apk add --no-cache github-cli; fi
ENV GH_NO_UPDATE_NOTIFIER=1
COPY profile.sh /etc/profile.d/github.sh
# Codex and OpenCode read their ask rules through their fixed list, which the scripts below rebuild.
COPY github.claude.json /etc/claude-code/managed-settings.d/github.json
COPY github.codex.toml /etc/codex/ask/github.toml
COPY github.opencode.json /etc/opencode/ask/github.json
RUN set -e; for s in /usr/local/lib/oshbx/mcp-list-*; do [ -f "$s" ] || continue; sh "$s"; done
# Read the configuration of Codex back, as the codex layer does: a bad rule fails here instead of at a session.
RUN --mount=type=tmpfs,target=/check HOME=/check TMPDIR=/check CODEX_HOME=/check \
    sh -c 'command -v codex >/dev/null || exit 0; exec codex app-server --print-startup-config --strict-config'
# Run the smoke check on tmpfs, so that it leaves no root-owned files in the image.
RUN --mount=type=tmpfs,target=/check HOME=/check TMPDIR=/check gh --version >/dev/null || { \
  echo "ERROR: the github plugin has no gh for this base: $(. /etc/os-release && echo "$ID $VERSION_ID"); build on alpine (base=alpine in config)" >&2; \
  exit 1; \
}
USER 1000
