# shellcheck shell=bash

github_push_post() {
  {
    sx -- gh auth setup-git &&
      # A plain set would replace the first line: the add flag keeps both.
      sx -- git config --global --replace-all url.https://github.com/.insteadOf git@github.com: &&
      sx -- git config --global --add url.https://github.com/.insteadOf ssh://git@github.com/
  } || echo "WARNING: could not set git up for GitHub; run 'gh auth setup-git' in the sandbox" >&2
}

github_image_built() { oshbx_runs gh; }
