# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
ARG BASE
FROM ${BASE}
USER root
# hadolint ignore=DL3018
RUN if command -v apk >/dev/null; then apk add --no-cache libstdc++ libgcc; fi
# Upstream image ships a musl binary (alpine base only).
COPY --from=ghcr.io/anomalyco/opencode:2.5.1@sha256:74533198ef795e10c1c9ba5379cf3df6c4ca7368574560c5cddfb0d926803f7e /usr/local/bin/opencode /usr/local/bin/opencode
# Root-owned under /etc so the sandbox user cannot modify it.
COPY opencode.jsonc sandbox.AGENTS.md /etc/opencode/
ENV OPENCODE_DISABLE_AUTOUPDATE=1
COPY profile.sh /etc/profile.d/opencode.sh
# Run the smoke check on tmpfs so it leaves no root-owned files in the image.
RUN --mount=type=tmpfs,target=/check HOME=/check TMPDIR=/check opencode --version >/dev/null || { \
  echo "ERROR: the layer of the opencode agent has no binary for this base: $(. /etc/os-release && echo "$ID $VERSION_ID"). Its binary comes from ghcr.io/anomalyco/opencode and is built for musl, which the alpine base has: build on alpine (base=alpine in config), or bring a layer of your own" >&2; \
  exit 1; \
}
USER 1000
