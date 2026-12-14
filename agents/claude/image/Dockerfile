# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
ARG BASE
# Download both libc variants in a separate stage so only the matching binary lands in the final layer.
FROM alpine:3.25.0@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc AS downloads
ADD --checksum=sha256:8337137ea962c5988e34ac3bcd0f1008b4fc0930b004c01137dd36600172218c https://downloads.claude.ai/claude-code-releases/2.1.340/linux-x64-musl/claude /downloads/claude-musl
ADD --checksum=sha256:cbb5466c580f0d0dbff671571eba215867736d43af8e7b894446fd4393aac5b4 https://downloads.claude.ai/claude-code-releases/2.1.340/linux-x64/claude /downloads/claude-glibc
RUN chmod 755 /downloads/claude-musl /downloads/claude-glibc

FROM ${BASE}
USER root
# hadolint ignore=DL3018
RUN if command -v apk >/dev/null; then apk add --no-cache libstdc++ libgcc; fi
# Root-owned under /etc so the sandbox user cannot modify it.
COPY managed-settings.json CLAUDE.md /etc/claude-code/
RUN --mount=type=bind,from=downloads,source=/downloads,target=/downloads \
    if /downloads/claude-glibc --version >/dev/null 2>&1; then bin=/downloads/claude-glibc; \
    elif /downloads/claude-musl --version >/dev/null 2>&1; then bin=/downloads/claude-musl; \
    else echo "ERROR: the layer of the claude agent has no binary for this base: $(. /etc/os-release && echo "$ID $VERSION_ID"). Claude Code 2.1.340 is published for x86_64 and aarch64 Linux with glibc or musl" >&2; exit 1; fi \
    && install -m 755 "$bin" /usr/local/bin/claude
ENV CLAUDE_CONFIG_DIR=/sandbox/.local/share/claude
USER 1000
