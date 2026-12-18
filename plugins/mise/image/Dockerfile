# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
ARG BASE
FROM ${BASE}
# Upstream ships a statically linked musl binary that runs on any Linux base.
COPY --from=ghcr.io/jdx/mise:2026.12.12@sha256:3119e488a7f5f3b7eee6d31dda8ce7f78709bdc3c84c17619ee8c9dbcc59cd3e /usr/local/bin/mise /usr/local/bin/mise
COPY mise.sh /etc/profile.d/mise.sh
