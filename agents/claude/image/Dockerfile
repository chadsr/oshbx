# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
ARG BASE
# Install both libc variants from npm in a separate stage so only the matching binary lands in the final layer.
FROM node:22-alpine@sha256:9b3daf9d7e9859e656fbee474011092d9235b866b0f845f6da7134b799d05518 AS downloads
WORKDIR /package
COPY package.json package-lock.json .npmrc ./
RUN npm ci --ignore-scripts \
  && cp node_modules/@anthropic-ai/claude-code-linux-x64-musl/claude /downloads/claude-musl \
  && cp node_modules/@anthropic-ai/claude-code-linux-x64/claude /downloads/claude-glibc

FROM ${BASE}
USER root
# hadolint ignore=DL3018
RUN if command -v apk >/dev/null; then apk add --no-cache libstdc++ libgcc; fi
# Root-owned under /etc so the sandbox user cannot modify it.
COPY managed-settings.json CLAUDE.md /etc/claude-code/
RUN --mount=type=bind,from=downloads,source=/downloads,target=/downloads \
    if /downloads/claude-glibc --version >/dev/null 2>&1; then bin=/downloads/claude-glibc; \
    elif /downloads/claude-musl --version >/dev/null 2>&1; then bin=/downloads/claude-musl; \
    else echo "ERROR: the layer of the claude agent has no binary for this base: $(. /etc/os-release && echo "$ID $VERSION_ID"). Claude Code is published for x86_64 and aarch64 Linux with glibc or musl" >&2; exit 1; fi \
    && install -m 755 "$bin" /usr/local/bin/claude
ENV CLAUDE_CONFIG_DIR=/sandbox/.local/share/claude
USER 1000
