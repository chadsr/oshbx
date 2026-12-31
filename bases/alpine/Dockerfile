# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
FROM alpine:3.25.1@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e

# hadolint ignore=DL3018
RUN apk add --no-cache bash git ca-certificates coreutils findutils grep sed gawk diffutils make curl jq ripgrep zstd

# OpenShell needs a passwd entry for the sandbox user.
# install -d changes the owner of only the directories that it names, so .local is listed too.
RUN addgroup -g 1000 sandbox \
  && adduser --uid 1000 --ingroup sandbox --home /sandbox --shell /bin/bash --disabled-password --no-create-home sandbox \
  && install -d -o sandbox -g sandbox -m 700 /sandbox \
  && install -d -o sandbox -g sandbox /sandbox/.config /sandbox/.cache /sandbox/.local \
    /sandbox/.local/share /sandbox/.local/state

# Leave the XDG variables unset, so that the tools use /sandbox/.config and /sandbox/.local by default.
ENV HOME=/sandbox
ENV DO_NOT_TRACK=1
COPY profile.sh /etc/profile.d/oshbx.sh
USER 1000
