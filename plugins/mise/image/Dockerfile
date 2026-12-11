# syntax=docker/dockerfile:1
ARG BASE
FROM ${BASE}
# Upstream ships a statically linked musl binary that runs on any Linux base.
COPY --from=ghcr.io/jdx/mise:2026.12.6@sha256:69dd5e24afd791466468353c293028f47ec9e6cf198f27924285c539db8d01ee /usr/local/bin/mise /usr/local/bin/mise
COPY mise.sh /etc/profile.d/mise.sh
