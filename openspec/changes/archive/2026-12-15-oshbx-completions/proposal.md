# Proposal

## Why

oshbx has ten commands, three options that each belong to one place on the command line,
and the agents that the user has linked.
The usage line and the README alone list them, and neither follows the user to the prompt.
Tab completion is how a shell user finds and spells such a command line, and bash,
zsh and fish each load it from a script that a project bundles.
The command line has a fixed form and a small vocabulary, so three short scripts cover it.

## What changes

- **The checkout bundles a completion script for bash, zsh and fish**, in `completions/`: `oshbx.bash`,
  `_oshbx` and `oshbx.fish`.
  A loaded script offers, at each word, what `oshbx` accepts there: every command, the agents,
  `-v` and `--version` and the directories at the first word.
  It offers `--force` after `pull` and `--volumes` after `prune`.
  After that come the directories where `[dir]` goes, and nothing once a command is complete.
- **The script reads the agents when it completes a word**, from the agents folder,
  so an agent linked after the loading of the script completes too.
- **The README says how to load each script**, in one line per shell.
- **A test file keeps the three scripts to the words oshbx accepts.**
  It runs the bash script on made-up command lines, and reads the other two as text, since CI lacks both zsh and fish.

Nothing is **BREAKING**.
The change leaves every command, option and name alone, and a script runs when the user loads it and at no other time.

## Capabilities

### New capabilities

- `shell-completion`: the words that the completion scripts of the checkout offer at each word of an oshbx command line.
  The scripts cover bash as well as zsh and fish.

### Modified capabilities

None.

## Impact

- **Code:** a new `completions/`.
  `oshbx` and `lib/oshbx/` don't change.
- **Tests:** `tests/shell-completion.bats`.
- **Documentation:** `README.md`.
- **Packages are out of scope.**
  A package holds `completions/` with the rest of the tree.
  Whether it links the scripts where the shells read them is for `oshbx-packaging-linux` to decide.
