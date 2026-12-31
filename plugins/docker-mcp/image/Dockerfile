# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
ARG BASE
FROM ${BASE}
USER root
# One file per plugin that starts sessions, in the directory that its fixed MCP list is written from.
COPY MCP_GATEWAY.opencode.json /etc/opencode/mcp/MCP_GATEWAY.json
COPY MCP_GATEWAY.claude.json /etc/claude-code/mcp/MCP_GATEWAY.json
COPY MCP_GATEWAY.codex.toml /etc/codex/mcp/MCP_GATEWAY.toml
RUN set -e; for s in /usr/local/lib/oshbx/mcp-list-*; do [ -f "$s" ] || continue; sh "$s"; done
USER 1000
