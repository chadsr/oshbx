# shell-completion Specification

## Purpose

The completion scripts of the checkout and the words they offer at each position of the oshbx command line.
One script exists for each of bash, zsh, and fish.

## Requirements

### Requirement: Completion scripts

The checkout SHALL hold a completion script for bash, one for zsh, and one for fish.
The three SHALL offer the same words,
and each script SHALL read the agents from the agents folder each time it completes a word.

#### Scenario: The commands and the options in the completion

- **WHEN** a shell reads one of the three scripts
- **THEN** the script offers every command of `command-interface`, `--force`, `--volumes`, `--with`, `-w`,
  `-v` and `--version`

#### Scenario: An agent linked later

- **WHEN** the user links an agent into the agents folder after the shell has loaded the script
- **THEN** the first word after `oshbx` offers that agent

### Requirement: The words offered

A loaded script SHALL offer the words that `command-interface` accepts at the current position.
It SHALL NOT offer anything else.
An agent SHALL be a directory of the agents folder.

#### Scenario: The first word

- **WHEN** the user completes the first word after `oshbx`, and the agents folder holds `claude` and `opencode`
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
  the agents.
  It SHALL NOT offer anything else

#### Scenario: A directory word

- **WHEN** the user completes the word after `stop`, `rebuild`, `discard`, `pull --force` or an agent
- **THEN** the script offers the directories that match the word.
  It SHALL NOT offer anything else

#### Scenario: The word after prune

- **WHEN** the user completes the word after `prune`
- **THEN** the script offers `--volumes` alone

#### Scenario: A word that takes none

- **WHEN** the user completes the word after `setup`, `ls`, `halt`, `diagnose`, `-v`, `--version` or `prune --volumes`,
  after a name of `plugins enable` or `plugins disable`, or after a command has its directory
- **THEN** the script doesn't offer a word

#### Scenario: The word after completion

- **WHEN** the user completes the word after `completion`
- **THEN** the script offers `bash`, `zsh` and `fish`.
  It SHALL NOT offer anything else

#### Scenario: The word after plugins

- **WHEN** the user completes the word after `plugins`
- **THEN** the script offers `enable` and `disable`.
  It SHALL NOT offer anything else

### Requirement: The help text of the commands

The scripts of zsh and of fish SHALL show a short help text beside each command of the first word,
and beside `enable` and `disable`.
A word SHALL have the same text in the two scripts.
The script of bash SHALL offer the same words without a text, which its shell can't show.

#### Scenario: The first word in zsh and fish

- **WHEN** the user lists the completions of the first word in zsh or in fish
- **THEN** every command has its help text, and the one of `plugins` says that it lists,
  enables and disables the bundled agents and plugins

#### Scenario: The word after plugins in zsh and fish

- **WHEN** the user lists the completions of the word after `plugins` in zsh or in fish
- **THEN** `enable` has a text that says it turns agents or plugins on, and `disable` one that says it turns them off

#### Scenario: The same texts

- **WHEN** the help texts of the script of zsh and of the script of fish are read next to each other
- **THEN** each word has the same text in both
