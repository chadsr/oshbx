# shellcheck shell=bash

mise_push_post() {
  [[ -f mise.toml || -f .mise.toml || -f .mise/config.toml || -f .config/mise.toml ]] || return 0
  rsh mise "$TARGET" ||
    echo "WARNING: could not install the tools of the repository with mise; run 'mise install' inside the sandbox" >&2
}

mise_image_built() { oshbx_runs; }
