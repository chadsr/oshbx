#!/bin/sh
# shellcheck shell=sh
oshbx_github_git() {
  # A plain set would replace the first line: the add flag keeps both.
  gh auth setup-git &&
    git config --global --replace-all url.https://github.com/.insteadOf git@github.com: &&
    git config --global --add url.https://github.com/.insteadOf ssh://git@github.com/ && return 0
  echo "could not set git up for GitHub; run 'gh auth setup-git' in the sandbox" >&2
  return 1
}
