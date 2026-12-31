#!/bin/sh
# shellcheck shell=sh
# Remove what the agent can have written before the config of the host goes in.
oshbx_opencode_clean() {
  rm -rf -- /sandbox/.config/opencode /sandbox/opencode.json /sandbox/opencode.jsonc \
    /sandbox/AGENTS.md /sandbox/CLAUDE.md /sandbox/.claude || return
  [ ! -w /sandbox/.opencode ] ||
    find /sandbox/.opencode -mindepth 1 -maxdepth 1 ! -name plan -exec rm -rf -- {} +
}
