# syntax=docker/dockerfile:1
ARG BASE
FROM ${BASE}
USER root
# hadolint ignore=DL3018
RUN if command -v apk >/dev/null; then apk add --no-cache libstdc++ libgcc; fi
# Upstream image ships a musl binary (alpine base only).
COPY --from=ghcr.io/anomalyco/opencode:2.5.0@sha256:4d08817c271938d26ddfdc7cf8fd59e5b8b4bc02819e9107caf23215e25cf5a8 /usr/local/bin/opencode /usr/local/bin/opencode
# Root-owned under /etc so the sandbox user cannot modify it.
COPY opencode.jsonc sandbox.AGENTS.md /etc/opencode/
ENV OPENCODE_DISABLE_AUTOUPDATE=1
# Run the smoke check on tmpfs so it leaves no root-owned files in the image.
RUN --mount=type=tmpfs,target=/check HOME=/check TMPDIR=/check opencode --version >/dev/null || { \
  echo "ERROR: the layer of the opencode agent has no binary for this base: $(. /etc/os-release && echo "$ID $VERSION_ID"). Its binary comes from ghcr.io/anomalyco/opencode and is built for musl, which the alpine base has: build on alpine (base=alpine in config), or bring a layer of your own" >&2; \
  exit 1; \
}
USER 1000
