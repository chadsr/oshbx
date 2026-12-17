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
  or after a command has its directory
- **THEN** the script doesn't offer a word

#### Scenario: The word after completion

- **WHEN** the user completes the word after `completion`
- **THEN** the script offers `bash`, `zsh` and `fish`.
  It SHALL NOT offer anything else
