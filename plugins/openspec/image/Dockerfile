# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
ARG BASE
# Install the JS package once and pick the matching musl or glibc node binary for BASE.
FROM node:22-alpine@sha256:9b3daf9d7e9859e656fbee474011092d9235b866b0f845f6da7134b799d05518 AS package
RUN npm install --global --prefix /usr/local --ignore-scripts @fission-ai/openspec@2.3.0

FROM node:22-trixie-slim@sha256:6f138b2427f117f27aa0fedc7bc6bec5b8f028607358adb015545218ba75e15e AS node-glibc

FROM ${BASE}
USER root
# Install under /usr/local because Landlock allows reading /usr but not /opt.
# hadolint ignore=DL3018
RUN if command -v apk >/dev/null; then apk add --no-cache libstdc++ libgcc; fi
COPY --from=package /usr/local/lib/node_modules/@fission-ai /usr/local/lib/node_modules/@fission-ai
COPY --chmod=755 openspec.sh /usr/local/bin/openspec
RUN --mount=type=bind,from=package,source=/usr/local/bin/node,target=/tmp/node-musl \
    --mount=type=bind,from=node-glibc,source=/usr/local/bin/node,target=/tmp/node-glibc \
    if /tmp/node-musl --version >/dev/null 2>&1; then node=/tmp/node-musl; \
    elif /tmp/node-glibc --version >/dev/null 2>&1; then node=/tmp/node-glibc; \
    else echo "ERROR: the layer of the openspec plugin has no node for this base: $(. /etc/os-release && echo "$ID $VERSION_ID"). Node.js 22 is built for x86_64 and aarch64 Linux with glibc or musl" >&2; exit 1; fi \
    && cp "$node" /usr/local/bin/node
USER 1000
