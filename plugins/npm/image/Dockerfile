# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
ARG BASE
# npm is JavaScript and the same on both; node is built for one libc.
FROM node:26.15.0-alpine@sha256:86e5f875d14818ce8131f24a3e8936c20694140045b8f03b645e60534852424e AS npm
FROM node:26.15.0-trixie-slim@sha256:d1bc497dd8ceb2b022365a924f667bca16d1cfe64079911ede70f426a8346818 AS node-glibc

FROM ${BASE}
USER root
# Install under /usr/local because Landlock allows reading /usr but not /opt.
# hadolint ignore=DL3018
RUN if command -v apk >/dev/null; then apk add --no-cache libstdc++ libgcc libatomic; fi
COPY --from=npm /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/npm
# The links of the image, where npm and npx are links into the package.
RUN ln -sf ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && ln -sf ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx
RUN --mount=type=bind,from=npm,source=/usr/local/bin/node,target=/usr/local/src/node-musl \
    --mount=type=bind,from=node-glibc,source=/usr/local/bin/node,target=/usr/local/src/node-glibc \
    for candidate in /usr/local/src/node-musl /usr/local/src/node-glibc; do \
      cp "$candidate" /usr/local/bin/node && /usr/local/bin/node --version && break; \
    done || { echo "ERROR: the layer of the npm plugin has no node for this base: $(. /etc/os-release && echo "$ID $VERSION_ID"). Node.js is built for x86_64 and aarch64 Linux with glibc or musl" >&2; exit 1; }
USER 1000
