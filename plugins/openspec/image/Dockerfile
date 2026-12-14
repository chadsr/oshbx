# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
ARG BASE
# Install the JS package once and pick the matching musl or glibc node binary for BASE.
FROM node:22.23.5-alpine@sha256:4e5e4d771c83a7427bf92fa7706b43a3bb0e0374ff2583319a4af2e46e05e694 AS package
WORKDIR /package
COPY package.json package-lock.json ./
RUN npm ci --ignore-scripts

FROM node:22.23.5-trixie-slim@sha256:f0960f8dc047f358e3fb428f36ccba21732194fa5f0cac849f401e63e62fb9e6 AS node-glibc

FROM ${BASE}
USER root
# Install under /usr/local because Landlock allows reading /usr but not /opt.
# hadolint ignore=DL3018
RUN if command -v apk >/dev/null; then apk add --no-cache libstdc++ libgcc libatomic; fi
COPY --from=package /package/node_modules /usr/local/lib/node_modules
COPY --chmod=755 openspec.sh /usr/local/bin/openspec
RUN --mount=type=bind,from=package,source=/usr/local/bin/node,target=/tmp/node-musl \
    --mount=type=bind,from=node-glibc,source=/usr/local/bin/node,target=/tmp/node-glibc \
    for candidate in /tmp/node-musl /tmp/node-glibc; do \
      cp "$candidate" /usr/local/bin/node && /usr/local/bin/node --version && break; \
    done || { echo "ERROR: the layer of the openspec plugin has no node for this base: $(. /etc/os-release && echo "$ID $VERSION_ID"). Node.js is built for x86_64 and aarch64 Linux with glibc or musl" >&2; exit 1; }
USER 1000
