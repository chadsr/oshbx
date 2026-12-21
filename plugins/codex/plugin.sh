# shellcheck shell=bash

oshbx_harness codex
oshbx_persist /sandbox/.local/share/codex

# Codex reads these over the host's entries, so the agent could plant overrides.
codex_push_clean() {
  sx -- rm -rf -- /sandbox/.local/share/codex/{config.toml,AGENTS.override.md,AGENTS.md,skills,hooks.json,agents,rules}
}

codex_push_post() {
  oshbx_copy_in "${CODEX_HOME:-$HOME/.codex}" codex /sandbox/.local/share config.toml AGENTS.md skills
  # Without a line for the checkout, Codex asks at each session whether to trust it.
  # The path has only letters, digits and dashes, so it doesn't need TOML escaping.
  local path="$TARGET"
  sx -- sh -c 'f=$1 path=$2
    mkdir -p "${f%/*}" || exit
    [ -e "$f" ] || : >"$f" || exit
    ! grep -qF -e "$3" -e "$4" "$f" || exit 0
    printf "\n[projects.\"%s\"]\ntrust_level = \"trusted\"\n" "$path" >>"$f"' \
    oshbx /sandbox/.local/share/codex/config.toml "$path" "\"$path\"" "'$path'"
}

codex_image_built() { oshbx_runs; }
