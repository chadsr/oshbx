#!/bin/sh
# shellcheck shell=sh
# Remove what the agent can have written before the config of the host goes in.
oshbx_claude_clean() {
  rm -rf -- /sandbox/.claude /sandbox/.claude.json /sandbox/CLAUDE.md \
    /sandbox/.local/share/claude/CLAUDE.md /sandbox/.local/share/claude/rules \
    /sandbox/.local/share/claude/settings.json /sandbox/.local/share/claude/agents \
    /sandbox/.local/share/claude/commands /sandbox/.local/share/claude/skills \
    /sandbox/.local/share/claude/hooks /sandbox/.local/share/claude/plugins
}
