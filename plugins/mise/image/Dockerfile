# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
ARG BASE
FROM ${BASE}
# Upstream ships a statically linked musl binary that runs on any Linux base.
COPY --from=ghcr.io/jdx/mise:2026.12.22@sha256:e1f5580ab239e3eee23fddfcc3c0695c59e9de6a54607d73f9389d13fa73d455 /usr/local/bin/mise /usr/local/bin/mise
COPY mise.sh /etc/profile.d/mise.sh
