# shellcheck shell=bash

oshbx_agent opencode
oshbx_persist /sandbox/.local/share/opencode data
oshbx_persist /sandbox/.local/state/opencode state
oshbx_persist /sandbox/.opencode/plan plan

# Clear agent-writable config locations before pushing host config.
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
