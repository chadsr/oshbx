# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
ARG BASE
FROM ${BASE}
# Upstream ships a statically linked musl binary that runs on any Linux base.
COPY --from=ghcr.io/jdx/mise:2026.12.21@sha256:8eef8038d0896623077a810dd6bfd9cf8056a7534f672d5569565f6ab3d3d9da /usr/local/bin/mise /usr/local/bin/mise
COPY mise.sh /etc/profile.d/mise.sh
