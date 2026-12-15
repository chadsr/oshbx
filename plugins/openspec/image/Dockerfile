# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
ARG BASE
# Install the JS package once and pick the matching musl or glibc node binary for BASE.
FROM node:26.14.0-alpine@sha256:454d0b047f8c94058fee4e5c4c05c6ff84eb61989321c334cbb6f343f295a9eb AS package
WORKDIR /package
COPY package.json package-lock.json ./
RUN npm ci --ignore-scripts

FROM node:26.14.0-trixie-slim@sha256:0266f6c9d930c7e62881a56f737231ea23fc02b0e96703da0784a09032f71389 AS node-glibc

FROM ${BASE}
USER root
# Install under /usr/local because Landlock allows reading /usr but not /opt.
# hadolint ignore=DL3018
RUN if command -v apk >/dev/null; then apk add --no-cache libstdc++ libgcc libatomic; fi
COPY --from=package /package/node_modules /usr/local/lib/node_modules
COPY --chmod=755 openspec.sh /usr/local/bin/openspec
ENV OPENSPEC_TELEMETRY=0
COPY profile.sh /etc/profile.d/openspec.sh
RUN --mount=type=bind,from=package,source=/usr/local/bin/node,target=/tmp/node-musl \
    --mount=type=bind,from=node-glibc,source=/usr/local/bin/node,target=/tmp/node-glibc \
    for candidate in /tmp/node-musl /tmp/node-glibc; do \
      cp "$candidate" /usr/local/bin/node && /usr/local/bin/node --version && break; \
    done || { echo "ERROR: the layer of the openspec plugin has no node for this base: $(. /etc/os-release && echo "$ID $VERSION_ID"). Node.js is built for x86_64 and aarch64 Linux with glibc or musl" >&2; exit 1; }
USER 1000
