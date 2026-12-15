# Proposal

## Why

oshbx has ten commands, three options that each belong to one place on the command line,
and as many agents as the user has linked.
The usage line and the README are the only places that list them, and neither follows the user to the prompt.
Tab completion is how a shell user finds and spells such a command line, and bash,
zsh and fish each load it from a script that a project ships.
The command line is fixed and small, so three short scripts cover it.

## What Changes

- **The checkout ships a completion script for bash, zsh and fish**, in `completions/`: `oshbx.bash`,
  `_oshbx` and `oshbx.fish`.
  A loaded script offers, at each word, what `oshbx` accepts there: every command, the agents,
  `-v` and `--version` and the directories at the first word; `--force` after `pull`; `--volumes` after `prune`;
  the directories where `[dir]` goes; and nothing once a command is complete.
- **The agents are read when a word is completed**, from the agents folder,
  so an agent linked after the script was loaded completes too.
- **The README says how to load each script**, in one line per shell.
- **A test file keeps the three scripts to the words oshbx accepts.**
  It runs the bash script on made-up command lines, and reads the other two as text,
  since neither zsh nor fish is installed in CI.

Nothing is **BREAKING**: no command, option or name changes, and nothing is loaded until the user loads it.

## Capabilities

### New Capabilities

- `shell-completion`: what the completion scripts of the checkout offer at each word of an oshbx command line, in bash,
  zsh and fish.

### Modified Capabilities

None.

## Impact

- **Code:** a new `completions/`.
  `oshbx` and `lib/oshbx/` do not change.
- **Tests:** `tests/shell-completion.bats`.
- **Documentation:** `README.md`.
- **Packages are out of scope.**
  A package holds `completions/` with the rest of the tree.
  Whether it links the scripts where the shells read them is for `oshbx-packaging-linux` to decide.
