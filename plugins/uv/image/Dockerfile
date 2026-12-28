# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
ARG BASE
# One image of uv for each libc. Renovate pins the digest of the index of each.
FROM ghcr.io/astral-sh/uv:0.14.0-alpine@sha256:790caf542e4feafeaf2e0bfcd0167d41ab8ce2931b6f9e5aa7c600387555752c AS uv-musl

# Its executables are at the root, where the alpine image has them under /usr/local/bin.
FROM ghcr.io/astral-sh/uv:0.14.0@sha256:63f073253f2826c7776cfd6072c08003422c4ada0ed87c7edc734ad2358f2c7f AS uv-glibc

FROM ${BASE}
USER root
# The mount stays out of /tmp: podman build 5.7 records /tmp as 0755 when a RUN mounts under it (buildah#6503).
# The musl build of uv is linked to musl, so the image for the libc of the base gives the executable.
RUN --mount=type=bind,from=uv-musl,source=/usr/local/bin/uv,target=/usr/local/src/uv-musl \
    --mount=type=bind,from=uv-glibc,source=/uv,target=/usr/local/src/uv-glibc \
    for libc in musl glibc; do \
      cp "/usr/local/src/uv-$libc" /usr/local/bin/uv && /usr/local/bin/uv --version && break; \
    done || { echo "ERROR: the layer of the uv plugin has no uv for this base: $(. /etc/os-release && echo "$ID $VERSION_ID"). uv is built for x86_64 and aarch64 Linux with glibc or musl" >&2; exit 1; }
USER 1000
