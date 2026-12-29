# Proposal

## Why

The agents and plugins that come with oshbx are off until the user copies
or links each directory into the configuration folder by hand.
The setup of the README says so in five lines.
At the prompt, the user can't see what exists, what's on and what's off.
Each remedy for "nothing is on" tells the user to put a directory somewhere.
`oshbx plugins`, with its `enable` and `disable`,
makes the bundled ones manageable from one place and prints the menu where the user needs it.
The completions say what each command does, in the shells that can show it.

## What Changes

- **`oshbx plugins enable NAME...` turns bundled agents and plugins on.**
  Each becomes a link in `agents/` or `plugins/` of the configuration folder,
  which stays the one place that says what's on.
  The names are checked as one list before the first link is made.
  A name that is on already is reported, and a name that exists nowhere stops the command,
  which points to `oshbx plugins`.
- **`oshbx plugins disable NAME...` turns one off.**
  It removes a link of the configuration folder and nothing else.
  A directory of the user's is theirs to remove, and the command says so.
- **`oshbx plugins` alone gives the overview.**
  It prints one line per bundled agent and plugin and per directory or link of the configuration folder,
  with `on` or `off` and where it comes from.
- **`plugins` runs before the plugins load.**
  It works on a fresh install, with a broken `config`, and with a plugin that fails to load,
  which `disable` then removes.
- **Each remedy for "nothing is on" names `oshbx plugins enable` in one short sentence.**
  That goes for `oshbx diagnose` too.
- **The completions offer `plugins`, then `enable` and `disable`, and nothing after them.** zsh
  and fish show a short help text beside every command.
- **The README's setup turns the agents and plugins on with one `oshbx plugins enable` line**,
  and the reference documents the command.

Nothing is **BREAKING**.
A directory or a link that's in the configuration folder stays on as it was.
What's new is that `oshbx plugins enable` and `oshbx plugins disable` write to the configuration folder,
which no command did.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `configuration`: a bundled one is off until `oshbx plugins enable` links it.
  The spec also covers `plugins` with `enable` and `disable`, what each takes and what it does.
  They alone write to the configuration folder.
  With no agent on, oshbx says to run `oshbx plugins enable`.
- `command-interface`: the command set gains `plugins [enable|disable NAME...]`, with the words it takes.
- `plugin-api`: `plugin.sh` isn't sourced for `plugins` either.
- `shell-completion`: the scripts offer `plugins`,
  and `enable` and `disable` after it. zsh and fish show a short help text beside every command.
- `diagnose`: with no agent on, the remedy names `oshbx plugins enable`.
- `packaging`: the README says to run `oshbx plugins enable` where it said to link by hand.

## Impact

- **Code:** `oshbx` (the command set, the usage, the dispatch of `plugins` and two remedies) and `lib/oshbx/plugin.sh`
  (the overview, `enable` and `disable`).
  Remedies change in `lib/oshbx/diagnose.sh`, `lib/oshbx/lifecycle.sh` and `lib/oshbx/compute_driver.sh`,
  but the loader doesn't change.
- **Completions:** `completions/oshbx.bash`, `completions/_oshbx` and `completions/oshbx.fish`.
  The scripts of zsh and fish carry a help text a command.
- **Tests:** `tests/configuration.bats`, `tests/command-interface.bats`, `tests/plugin-api.bats`,
  `tests/shell-completion.bats` and `tests/diagnose.bats`.
- **Docs:** `README.md` and `docs/reference.md`.
- **No new dependency.**
  The commands use `ln -s`, `rm` and `readlink -f`, which `oshbx` needs already.
- **Changes in flight edit the README.**
  `oshbx-keyring-plugin` edits the table of the bundled and the snippet of the setup,
  and `oshbx-anthropic-profile` edits the snippet. design.md says how this change keeps out of their way.
