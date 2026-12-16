# Spec Delta

## ADDED Requirements

### Requirement: The completion command

`oshbx completion bash`, `oshbx completion zsh` and `oshbx completion fish` SHALL print the completion script of
that shell to stdout and exit with status 0.
They SHALL work without a configuration file and outside any repository.
`completion` SHALL take one of the three words alone: none,
another word or a second word SHALL print the usage to stderr and exit with status 1.

#### Scenario: The completion script

- **WHEN** `oshbx completion bash`, `oshbx completion zsh` or `oshbx completion fish` runs outside any git repository
  and without a configuration file
- **THEN** it prints the completion script of that shell to stdout and exits with status 0

#### Scenario: A word after completion

- **WHEN** `oshbx completion`, `oshbx completion sh` or `oshbx completion bash extra` runs
- **THEN** oshbx prints the usage to stderr and exits with status 1

## MODIFIED Requirements

### Requirement: Command set

oshbx SHALL offer these commands: a session, `oshbx [dir]` or `oshbx <agent> [dir]`; `push`, `pull`, `pull --force`,
`stop`, `rebuild` and `discard`, each with `[dir]`; and `prune`, `setup`, `ls`, `halt` and `diagnose`, without one.
`completion bash`, `completion zsh` and `completion fish` SHALL be commands too.

#### Scenario: A repository command without a directory

- **WHEN** `oshbx push` runs without a directory
- **THEN** it acts on the repository that contains the current directory

#### Scenario: A repository command with a directory

- **WHEN** `oshbx push ../other` runs
- **THEN** it acts on the repository that contains `../other`

#### Scenario: A command outside any repository

- **WHEN** `oshbx ls`, `oshbx halt`, `oshbx prune`, `oshbx setup` or `oshbx diagnose` runs outside any git repository
- **THEN** the command runs without resolving a directory
