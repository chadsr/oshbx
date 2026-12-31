# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
ARG BASE
# npm installs all four packages here. Only the one that runs on the base goes into the image.
FROM node:26.15.1-alpine@sha256:5f34ae846dc28d3666d2929d94301a3cf79ca946c36f467525ee869dfb171e33 AS package
WORKDIR /package
COPY package.json package-lock.json .npmrc ./
RUN npm ci --ignore-scripts

FROM ${BASE}
USER root
# hadolint ignore=DL3018
RUN if command -v apk >/dev/null; then apk add --no-cache libstdc++ libgcc; fi
# Root-owned under /etc, so that the sandbox user can't modify it. The instruction lines of the plugins, which
# oshbx stages beside the files of the layer, come after the text of oshbx in the file of Claude Code.
COPY managed-settings.json /etc/claude-code/
COPY CLAUDE.md oshbx-instructions.md /tmp/
RUN { cat /tmp/CLAUDE.md; printf '\n'; cat /tmp/oshbx-instructions.md; } >/etc/claude-code/CLAUDE.md \
    && rm /tmp/CLAUDE.md /tmp/oshbx-instructions.md
# The script writes the fixed list of MCP servers from the files of /etc/claude-code/mcp.
COPY mcp-list /usr/local/lib/oshbx/mcp-list-claude
RUN sh /usr/local/lib/oshbx/mcp-list-claude
COPY install.sh /tmp/install-claude.sh
# The mount isn't under /tmp: podman build 5.7 records /tmp as 0755 when a RUN mounts under it (buildah#6503).
RUN --mount=type=bind,from=package,source=/package/node_modules/@anthropic-ai,target=/usr/local/src/claude-packages \
    sh /tmp/install-claude.sh && rm /tmp/install-claude.sh
ENV CLAUDE_CONFIG_DIR=/sandbox/.local/share/claude
COPY profile.sh /etc/profile.d/claude.sh
USER 1000
