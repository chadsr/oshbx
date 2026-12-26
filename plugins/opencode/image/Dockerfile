# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
ARG BASE
FROM ${BASE}
USER root
# hadolint ignore=DL3018
RUN if command -v apk >/dev/null; then apk add --no-cache libstdc++ libgcc; fi
# The upstream image ships a musl binary, so this layer needs the alpine base.
COPY --from=ghcr.io/anomalyco/opencode:2.6.6@sha256:26b99bad81464381a53abfc5abc4e958432b6e28479a7fd8bf916099cd303263 /usr/local/bin/opencode /usr/local/bin/opencode
# Root-owned under /etc so the sandbox user cannot modify it.
# oshbx stages oshbx-instructions.md beside the files of the layer: the instruction lines of the plugins.
COPY opencode.jsonc sandbox.AGENTS.md oshbx-instructions.md /etc/opencode/
# The script writes the fixed list of MCP servers from the files of /etc/opencode/mcp.
COPY mcp-list /usr/local/lib/oshbx/mcp-list-opencode
RUN sh /usr/local/lib/oshbx/mcp-list-opencode
ENV OPENCODE_DISABLE_AUTOUPDATE=1
COPY profile.sh /etc/profile.d/opencode.sh
# Run the smoke check on tmpfs so it leaves no root-owned files in the image.
RUN --mount=type=tmpfs,target=/check HOME=/check TMPDIR=/check opencode --version >/dev/null || { \
  echo "ERROR: the layer of the opencode agent has no binary for this base: $(. /etc/os-release && echo "$ID $VERSION_ID"). Its binary comes from ghcr.io/anomalyco/opencode and is built for musl, which the alpine base has: build on alpine (base=alpine in config), or bring a layer of your own" >&2; \
  exit 1; \
}
USER 1000
