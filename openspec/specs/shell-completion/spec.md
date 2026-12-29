# shell-completion Specification

## Purpose

The completion scripts of the checkout and the words they offer at each position of the oshbx command line.
One script exists for each of bash, zsh, and fish.

## Requirements

### Requirement: The words offered

A loaded script SHALL offer the words that `command-interface` accepts at the current position.
It SHALL NOT offer anything else.
A harness SHALL be a plugin that is on whose `plugin.conf` holds a `harness` line.

#### Scenario: The first word

- **WHEN** the user completes the first word after `oshbx`, and the harnesses `claude` and `opencode` are on
- **THEN** the script offers every command, `claude`, `opencode`, `-v`, `--version`, `--with`,
  `-w` and the directories that match the word.
  It SHALL NOT offer anything else

#### Scenario: The word after pull

- **WHEN** the user completes the word after `pull`
- **THEN** the script offers `--force` and the directories that match the word.
  It SHALL NOT offer anything else

#### Scenario: The word after push

- **WHEN** the user completes the word after `push`
- **THEN** the script offers `--with`, `-w` and the directories that match the word.
  It SHALL NOT offer anything else

#### Scenario: The value of with

- **WHEN** the user completes the value of `--with` or `-w`
- **THEN** the shell completes the files and directories that match the word, and the script doesn't offer a word

#### Scenario: After a value of with

- **WHEN** the user completes the word after a value of `--with` or `-w`
- **THEN** the script offers `--with`, `-w` and the directories that match the word, and, at the start of a session,
  the harnesses.
  It SHALL NOT offer anything else

#### Scenario: A directory word

- **WHEN** the user completes the word after `stop`, `rebuild`, `discard`, `discard --state`,
  `pull --force` or a harness
- **THEN** the script offers the directories that match the word.
  It SHALL NOT offer anything else

#### Scenario: The word after prune

- **WHEN** the user completes the word after `prune`
- **THEN** the script offers `--state` alone

#### Scenario: The word after discard

- **WHEN** the user completes the word after `discard`
- **THEN** the script offers `--state` and the directories that match the word.
  It SHALL NOT offer anything else

#### Scenario: A word that takes none

- **WHEN** the user completes the word after `setup`, `ls`, `halt`, `diagnose`, `help`, `-v`, `--version`,
  `prune --state`, `discard --state` or `completion bash`, after a name of `plugins GROUP default`,
  or after a command has its directory
- **THEN** the script doesn't offer a word

#### Scenario: The word after completion

- **WHEN** the user completes the word after `completion`
- **THEN** the script offers `bash`, `zsh` and `fish`.
  It SHALL NOT offer anything else

#### Scenario: The word after plugins

- **WHEN** the user completes the word after `plugins`
- **THEN** the script offers `enable`, `disable`, `wants`, `harness` and `credential`.
  It SHALL NOT offer anything else

#### Scenario: The word after a group

- **WHEN** the user completes the word after `plugins harness` or `plugins credential`
- **THEN** the script offers `default` alone.
  It SHALL NOT offer anything else

#### Scenario: The plugins that are off

- **WHEN** the user completes a name after `plugins enable`, or after a name of it,
  and `claude` and `opencode` are on while `codex`, `docker` and `mise` are off
- **THEN** the script offers `codex`, `docker` and `mise`, and `--yes` at the first place alone.
  It SHALL NOT offer a plugin that is on, or anything else

#### Scenario: The plugins that are on

- **WHEN** the user completes a name after `plugins disable`, or after a name of it,
  and `claude` and `opencode` are on while `codex` is off
- **THEN** the script offers `claude` and `opencode`.
  It SHALL NOT offer a plugin that is off, or anything else

#### Scenario: The plugins for wants

- **WHEN** the user completes a name after `plugins wants`, or after a name of it
- **THEN** the script offers every plugin, on or off, and no other word

#### Scenario: The harnesses that are on

- **WHEN** the user completes the word after `plugins harness default`, the harnesses are `claude`,
  `opencode` and `codex`, and `claude` and `opencode` are on
- **THEN** the script offers `claude`, `opencode` and `codex`.
  It SHALL NOT offer a plugin of another group, or anything else

#### Scenario: The credential plugins that are on

- **WHEN** the user completes the word after `plugins credential default`,
  and the credential plugins are `pass` and `keychain-macos`
- **THEN** the script offers `pass` and `keychain-macos`.
  It SHALL NOT offer a harness, or anything else

#### Scenario: A harness with its description

- **WHEN** the user completes the first word after `oshbx` in zsh or in fish, and the harness `opencode` is on
- **THEN** `opencode` comes with the text of the `description` line of its `plugin.conf`,
  which says it starts a session of OpenCode

### Requirement: The help text of the commands

The scripts of zsh and fish SHALL show a short help text beside each command of the first word.
They show it beside `enable`, `disable`, `wants`, `harness`, `credential`, `default` and `--state`, the same in both.
The script of bash SHALL offer the same words without a text.
The text of `plugins` SHALL say that it lists, enables and disables the plugins.
The text of `discard` says that it forgets the sandbox and keeps its tree under a git ref.
`--state` says that what was saved goes too.

#### Scenario: The first word in zsh and fish

- **WHEN** the user lists the completions of the first word in zsh or in fish
- **THEN** every command has its help text.
  The one of `plugins` says that it lists, enables and disables the plugins.
  The text of `discard` says that it forgets the sandbox and keeps its tree.

#### Scenario: The word after plugins in zsh and fish

- **WHEN** the user lists the completions of the word after `plugins` in zsh or in fish
- **THEN** `enable` has a text that says it turns plugins on, and `disable` one that says it turns them off.
  `wants` has one that says it shows the wants of a plugin.
  For `harness` and `credential`, the text says it lists the group

#### Scenario: The word after a group in zsh and fish

- **WHEN** the user lists the completions of the word after `plugins harness` in zsh or in fish
- **THEN** `default` has a text that says it sets the default harness

#### Scenario: The state option in zsh and fish

- **WHEN** the user lists the completions of the word after `prune` or `discard` in zsh or in fish
- **THEN** `--state` has a text that says that what was saved goes too

#### Scenario: The same texts

- **WHEN** the help texts of the script of zsh and of the script of fish are read next to each other
- **THEN** each word has the same text in both

### Requirement: The completion scripts

The checkout SHALL hold a completion script for bash, one for zsh, and one for fish.
The three SHALL offer the same words.
Each script SHALL read the plugins that are on from `config` each time it completes a word.
It SHALL tell a harness by the `harness` line of its `plugin.conf`.
The text comes from the `description` line of it,
in `plugins/` of the configuration folder or beside the entry point of oshbx.

#### Scenario: The commands and the options in the completion

- **WHEN** a shell reads one of the three scripts
- **THEN** the script offers every command of `command-interface`, `--force`, `--state`, `--yes`, `--with`, `-w`,
  `-v` and `--version`

#### Scenario: The first word in bash

- **WHEN** the user completes the first word after `oshbx` in bash
- **THEN** the script offers every command and prints nothing on stderr

#### Scenario: A harness turned on later

- **WHEN** the user turns a harness on after the shell has loaded the script
- **THEN** the first word after `oshbx` offers that harness

#### Scenario: A harness the user wrote

- **WHEN** the user writes a plugin in the plugins folder whose `plugin.conf` holds a `harness` line, turns it on,
  and completes the first word after `oshbx`
- **THEN** the script offers it

#### Scenario: A bundled harness

- **WHEN** the bundled harness `claude` is on and `plugins/` of the configuration folder has no entry called `claude`
- **THEN** the first word after `oshbx` offers `claude`
