# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
ARG BASE
FROM ${BASE}
USER root
# hadolint ignore=DL3018
RUN if command -v apk >/dev/null; then apk add --no-cache github-cli; fi
ENV GH_NO_UPDATE_NOTIFIER=1
COPY profile.sh /etc/profile.d/github.sh
# Run the smoke check on tmpfs so it leaves no root-owned files in the image.
RUN --mount=type=tmpfs,target=/check HOME=/check TMPDIR=/check gh --version >/dev/null || { \
  echo "ERROR: the github plugin has no gh for this base: $(. /etc/os-release && echo "$ID $VERSION_ID"); build on alpine (base=alpine in config)" >&2; \
  exit 1; \
}
USER 1000
