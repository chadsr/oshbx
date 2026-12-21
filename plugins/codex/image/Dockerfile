# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
ARG BASE
# npm installs the platform package of the build here. The final stage copies its tree alone.
FROM node:26.15.0-alpine@sha256:86e5f875d14818ce8131f24a3e8936c20694140045b8f03b645e60534852424e AS package
WORKDIR /package
COPY package.json package-lock.json ./
RUN npm ci --ignore-scripts

FROM ${BASE}
USER root
ENV CODEX_HOME=/sandbox/.local/share/codex
# Codex keeps its state there and warns when it is missing.
RUN mkdir -p "$CODEX_HOME" && chown 1000:1000 "$CODEX_HOME"
# Codex looks for rg and other tools next to its binary, so the whole package tree is copied.
RUN --mount=type=bind,from=package,source=/package/node_modules/@openai,target=/tmp/codex-packages \
    case "$(uname -m)" in aarch64 | arm64) set -- codex-linux-arm64 aarch64-unknown-linux-musl ;; *) set -- codex-linux-x64 x86_64-unknown-linux-musl ;; esac; \
    tree="/tmp/codex-packages/$1/vendor/$2"; \
    if [ ! -x "$tree/bin/codex" ]; then \
      echo "ERROR: the layer of the codex plugin has no binary of Codex for this base: $(. /etc/os-release && echo "$ID $VERSION_ID"). npm ci installed no package of Codex for $(uname -m), so this image can't provide it here." >&2; \
      exit 1; \
    fi; \
    install -d /usr/local/lib/codex && cp -R "$tree/." /usr/local/lib/codex/
# Run on tmpfs, since Codex writes helper files at each start and would leave them root-owned.
RUN --mount=type=tmpfs,target=/check HOME=/check TMPDIR=/check CODEX_HOME=/check /usr/local/lib/codex/bin/codex --version
COPY --chmod=755 codex.sh /usr/local/bin/codex
COPY profile.sh /etc/profile.d/codex.sh
COPY managed_config.toml /etc/codex/
# Codex doesn't read AGENTS.md from /etc/codex, so its admin file embeds sandbox.AGENTS.md as a TOML string.
# The string goes before the rest of the file: a top-level key can't come after a table.
COPY requirements.toml sandbox.AGENTS.md /tmp/
RUN { printf 'additional_developer_instructions = %s\n' "'''"; cat /tmp/sandbox.AGENTS.md; printf "'''\n"; cat /tmp/requirements.toml; } >/etc/codex/requirements.toml \
    && rm /tmp/sandbox.AGENTS.md /tmp/requirements.toml
# The script writes the fixed list of MCP servers from the files of /etc/codex/mcp.
COPY mcp-list /usr/local/lib/oshbx/mcp-list-codex
RUN sh /usr/local/lib/oshbx/mcp-list-codex
# Reading the configuration back makes a bad key or rule fail at the build, not at a session.
RUN --mount=type=tmpfs,target=/check HOME=/check TMPDIR=/check CODEX_HOME=/check \
    codex app-server --print-startup-config --strict-config
USER 1000
