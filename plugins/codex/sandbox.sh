#!/bin/sh
# shellcheck shell=sh
# Codex gives these priority over the entries of the host, and the agent can plant overrides here.
oshbx_codex_clean() {
  rm -rf -- /sandbox/.local/share/codex/config.toml /sandbox/.local/share/codex/AGENTS.override.md \
    /sandbox/.local/share/codex/AGENTS.md /sandbox/.local/share/codex/skills \
    /sandbox/.local/share/codex/hooks.json /sandbox/.local/share/codex/agents /sandbox/.local/share/codex/rules
}

# Without a line for the checkout, Codex asks at each session whether to trust it.
# The path has only letters, digits and dashes, so it doesn't need TOML escaping.
oshbx_codex_trust() {
  f=/sandbox/.local/share/codex/config.toml
  path=$1
  mkdir -p "${f%/*}" || return 1
  [ -e "$f" ] || : >"$f" || return 1
  ! grep -qF -e "\"$path\"" -e "'$path'" "$f" || return 0
  printf "\n[projects.\"%s\"]\ntrust_level = \"trusted\"\n" "$path" >>"$f" && return 0
  echo "Codex will ask at each session whether to trust $path. To trust it by hand, add to config.toml:" >&2
  echo "  [projects.\"$path\"] with trust_level = \"trusted\"" >&2
  return 1
}
