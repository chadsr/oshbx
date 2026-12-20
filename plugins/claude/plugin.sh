# shellcheck shell=bash

oshbx_harness claude
oshbx_persist /sandbox/.local/share/claude

# Remove what the agent could have written before the host's config goes in.
claude_push_clean() {
  sx -- rm -rf -- /sandbox/.claude /sandbox/.claude.json /sandbox/CLAUDE.md \
    /sandbox/.local/share/claude/{CLAUDE.md,rules,settings.json,agents,commands,skills,hooks,plugins}
}

claude_push_post() {
  oshbx_copy_in "${CLAUDE_CONFIG_DIR:-$HOME/.claude}" claude /sandbox/.local/share \
    CLAUDE.md rules settings.json agents commands skills hooks
}

claude_image_built() { oshbx_runs; }
