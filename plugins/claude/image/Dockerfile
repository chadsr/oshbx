# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
ARG BASE
# npm installs all four binaries here, so only the one that runs on the base goes into the image.
FROM node:26.15.0-alpine@sha256:86e5f875d14818ce8131f24a3e8936c20694140045b8f03b645e60534852424e AS package
WORKDIR /package
COPY package.json package-lock.json .npmrc ./
RUN npm ci --ignore-scripts

FROM ${BASE}
USER root
# hadolint ignore=DL3018
RUN if command -v apk >/dev/null; then apk add --no-cache libstdc++ libgcc; fi
# Root-owned under /etc so the sandbox user cannot modify it.
COPY managed-settings.json CLAUDE.md /etc/claude-code/
# The script writes the fixed list of MCP servers from the files of /etc/claude-code/mcp.
COPY mcp-list /usr/local/lib/oshbx/mcp-list-claude
RUN sh /usr/local/lib/oshbx/mcp-list-claude
RUN --mount=type=bind,from=package,source=/package/node_modules/@anthropic-ai,target=/tmp/claude-packages \
    case "$(uname -m)" in aarch64 | arm64) set -- arm64 x64 ;; *) set -- x64 arm64 ;; esac; \
    for arch; do for suffix in "" -musl; do \
      bin="/tmp/claude-packages/claude-code-linux-$arch$suffix/claude"; \
      if "$bin" --version >/dev/null 2>&1; then exec install -m 755 "$bin" /usr/local/bin/claude; fi; \
    done; done; \
    echo "ERROR: the layer of the claude agent has no binary for this base: $(. /etc/os-release && echo "$ID $VERSION_ID"). Claude Code is published for x86_64 and aarch64 Linux with glibc or musl" >&2; \
    exit 1
ENV CLAUDE_CONFIG_DIR=/sandbox/.local/share/claude
COPY profile.sh /etc/profile.d/claude.sh
USER 1000
