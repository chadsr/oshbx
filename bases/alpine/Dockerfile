# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
FROM alpine:3.25.0@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc

# hadolint ignore=DL3018
RUN apk add --no-cache bash git ca-certificates

# OpenShell needs a passwd entry for the sandbox user.
# install -d chowns only the directories it names, so .local is listed too.
RUN addgroup -g 1000 sandbox \
  && adduser --uid 1000 --ingroup sandbox --home /sandbox --shell /bin/bash --disabled-password --no-create-home sandbox \
  && install -d -o sandbox -g sandbox -m 700 /sandbox \
  && install -d -o sandbox -g sandbox /sandbox/.config /sandbox/.cache /sandbox/.local \
    /sandbox/.local/share /sandbox/.local/state

# Leave XDG variables unset so tools default to /sandbox/.config and /sandbox/.local.
ENV HOME=/sandbox
ENV DO_NOT_TRACK=1
COPY profile.sh /etc/profile.d/oshbx.sh
USER 1000
