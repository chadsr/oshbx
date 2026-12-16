# Spec Delta

## MODIFIED Requirements

### Requirement: The words offered

A loaded script SHALL offer the words that `command-interface` accepts at the current position.
It SHALL NOT offer anything else.
An agent SHALL be a directory of the agents folder.

#### Scenario: The first word

- **WHEN** the user completes the first word after `oshbx`, and the agents folder holds `claude` and `opencode`
- **THEN** the script offers every command, `claude`, `opencode`, `-v`,
  `--version` and the directories that match the word.
  It SHALL NOT offer anything else

#### Scenario: The word after pull

- **WHEN** the user completes the word after `pull`
- **THEN** the script offers `--force` and the directories that match the word.
  It SHALL NOT offer anything else

#### Scenario: A directory word

- **WHEN** the user completes the word after `push`, `stop`, `rebuild`, `discard`, `pull --force` or an agent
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
