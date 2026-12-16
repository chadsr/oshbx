# Proposal

## Why

`packaging/stage.sh` does two jobs, and one of them drives bash,
zsh and fish through a pseudo-terminal to prove what the completion scripts offer,
although the scripts have their own tests.
CI installs three shell packages for that job.
A user of the tarball or of a checkout has no command for a completion script.

## What Changes

- **`oshbx completion bash|zsh|fish` prints a completion script.**
  `gh`, `kubectl` and `docker` name their command the same way.
- **`packaging/stage.sh` becomes `packaging/stage.sh`.**
  It stages the tree for nFPM and does nothing else.
- **CI runs `oshbx --version` after each install.**
  The links of the package and the words the shells offer are no longer checked there, and `bash-completion`,
  `zsh` and `fish` are no longer installed for it.
- **The README loads the completions of a tarball or of a checkout through the command**, for bash and for fish.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `command-interface`: "Command set" lists `completion`, and a new requirement states what the command prints.
- `shell-completion`: "The words offered" gains the word after `completion`.

## Impact

Code: `oshbx`, the three scripts of `completions/`, `packaging/stage.sh`,
`.github/workflows/ci.yml` and `.github/workflows/release.yml`.

Tests: `tests/command-interface.bats` and `tests/shell-completion.bats`.

Docs: `README.md` and `docs/reference.md`.
