# shell-completion Specification

## Purpose

Completion for the oshbx command line: which scripts the checkout ships, for bash, zsh and fish,
and what they offer at each word.

## Requirements

### Requirement: Completion scripts

The checkout SHALL hold a completion script for bash, one for zsh and one for fish.
The three SHALL offer the same words, and the agents SHALL be read from the agents folder each time a word is completed.

#### Scenario: Every command and option is named

- **WHEN** the three scripts are read
- **THEN** each names every command of `command-interface`, `--force`, `--volumes`, `-v` and `--version`

#### Scenario: An agent linked later

- **WHEN** an agent is linked into the agents folder after the script was loaded
- **THEN** the first word after `oshbx` offers that agent

### Requirement: The words offered

A loaded script SHALL offer the words that `command-interface` accepts at the word being completed, and nothing else.
An agent SHALL be a directory of the agents folder.

#### Scenario: The first word

- **WHEN** the user completes the first word after `oshbx`, and the agents folder holds `claude` and `opencode`
- **THEN** every command, `claude`, `opencode`, `-v`, `--version` and the directories that match the word are offered,
  and nothing else

#### Scenario: The word after pull

- **WHEN** the user completes the word after `pull`
- **THEN** `--force` and the directories that match the word are offered, and nothing else

#### Scenario: A directory word

- **WHEN** the user completes the word after `push`, `stop`, `rebuild`, `discard`, `pull --force` or an agent
- **THEN** the directories that match the word are offered, and nothing else

#### Scenario: The word after prune

- **WHEN** the user completes the word after `prune`
- **THEN** `--volumes` alone is offered

#### Scenario: A word that takes none

- **WHEN** the user completes the word after `setup`, `ls`, `halt`, `diagnose`, `-v`, `--version` or `prune --volumes`,
  or after a command has its directory
- **THEN** nothing is offered
