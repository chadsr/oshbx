# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
ARG BASE
# Each stage installs the four executables. The one for the architecture and libc of the base is picked below.
FROM node:26.15.1-alpine@sha256:5f34ae846dc28d3666d2929d94301a3cf79ca946c36f467525ee869dfb171e33 AS package-musl
WORKDIR /package
COPY package.json package-lock.json .npmrc ./
RUN npm ci --ignore-scripts

FROM node:26.15.1-trixie-slim@sha256:a74d637856659a6f5bb7e8e815a0c9c0be1901711ae0d0279c1e8a53e8d0c27e AS package-glibc
WORKDIR /package
COPY package.json package-lock.json .npmrc ./
RUN npm ci --ignore-scripts

FROM ${BASE}
USER root
# Install under /usr/local because Landlock allows reading /usr but not /opt.
# hadolint ignore=DL3018
RUN if command -v apk >/dev/null; then apk add --no-cache libstdc++ libgcc libatomic; fi
# The mount stays out of /tmp: podman build 5.7 records /tmp as 0755 when a RUN mounts under it (buildah#6503).
# The executable of pnpm is statically linked, and the one for the libc of the base goes in all the same:
# the stage whose node runs on the base names the libc, and uname names the architecture.
RUN --mount=type=bind,from=package-musl,source=/package/node_modules/@pnpm,target=/usr/local/src/pnpm-musl \
    --mount=type=bind,from=package-glibc,source=/package/node_modules/@pnpm,target=/usr/local/src/pnpm-glibc \
    --mount=type=bind,from=package-musl,source=/usr/local/bin/node,target=/usr/local/src/node-musl \
    --mount=type=bind,from=package-glibc,source=/usr/local/bin/node,target=/usr/local/src/node-glibc \
    case "$(uname -m)" in aarch64 | arm64) arch=arm64 ;; *) arch=x64 ;; esac; \
    for libc in musl glibc; do \
      case "$libc" in musl) exe=exe.linux-$arch-musl ;; *) exe=exe.linux-$arch ;; esac; \
      cp "/usr/local/src/node-$libc" /usr/local/bin/node && /usr/local/bin/node --version \
      && cp "/usr/local/src/pnpm-$libc/$exe/pnpm" /usr/local/bin/pnpm && break; \
    done || { echo "ERROR: the layer of the pnpm plugin has no pnpm and node for this base: $(. /etc/os-release && echo "$ID $VERSION_ID"). pnpm and Node.js are built for x86_64 and aarch64 Linux with glibc or musl" >&2; exit 1; }
USER 1000
