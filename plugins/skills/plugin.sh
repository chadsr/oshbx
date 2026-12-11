# shellcheck shell=bash

skills_push_clean() { sx -- rm -rf -- /sandbox/.agents/skills; }
skills_push_post() {
  local skills="$HOME/.agents/skills"
  [[ -d "$skills" ]] || {
    echo "WARNING: no skills directory at $HOME/.agents/skills; the sandbox runs without skills" >&2
    return 0
  }
  oshbx_copy_in "$skills" skills /sandbox/.agents
}
