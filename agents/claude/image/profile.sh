# shellcheck shell=sh
# readonly: a profile on the home volume cannot override it.
readonly CLAUDE_CONFIG_DIR=/sandbox/.local/share/claude
export CLAUDE_CONFIG_DIR
