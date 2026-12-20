# shellcheck shell=bash

oshbx_harness opencode
oshbx_persist /sandbox/.local/share/opencode
oshbx_persist /sandbox/.local/state/opencode
oshbx_persist /sandbox/.opencode/plan

# Remove what the agent could have written before the host's config goes in.
opencode_push_clean() {
  sx -- sh -c '
    rm -rf -- /sandbox/.config/opencode /sandbox/opencode.json /sandbox/opencode.jsonc \
      /sandbox/AGENTS.md /sandbox/CLAUDE.md /sandbox/.claude || exit
    [ ! -w /sandbox/.opencode ] || find /sandbox/.opencode -mindepth 1 -maxdepth 1 ! -name plan -exec rm -rf -- {} +
  '
}

opencode_push_post() {
  oshbx_copy_in "${XDG_CONFIG_HOME:-$HOME/.config}/opencode" opencode /sandbox/.config \
    AGENTS.md agents cli.json commands dcp.jsonc opencode.jsonc
}

opencode_image_built() { oshbx_runs; }
