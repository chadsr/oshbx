# Spec Delta

## MODIFIED Requirements

### Requirement: Command set

oshbx SHALL offer these commands: a session, `oshbx [dir]` or `oshbx <agent> [dir]`; `push`, `pull`, `pull --force`,
`stop`, `rebuild` and `discard`, each with `[dir]`; and `prune`, `setup`, `ls`, `halt`, `diagnose` and `plugins`,
without one.
`plugins` SHALL take either nothing, or `enable` or `disable` with one name or more, and none of them a directory.
`completion bash`, `completion zsh` and `completion fish` SHALL be commands too.

#### Scenario: A repository command without a directory

- **WHEN** `oshbx push` runs without a directory
- **THEN** it acts on the repository that contains the current directory

#### Scenario: A repository command with a directory

- **WHEN** `oshbx push ../other` runs
- **THEN** it acts on the repository that contains `../other`

#### Scenario: A command outside any repository

- **WHEN** `oshbx ls`, `oshbx halt`, `oshbx prune`, `oshbx setup`, `oshbx diagnose`, `oshbx plugins`,
  `oshbx plugins enable <name>` or `oshbx plugins disable <name>` runs outside any git repository
- **THEN** the command runs without resolving a directory

## ADDED Requirements

### Requirement: The words of the plugins command

`plugins` SHALL take nothing, or `enable` or `disable` with one name or more and no option.
Any other word, a missing name or an option SHALL print the usage to stderr and exit with status 1.

#### Scenario: A word that is no subcommand

- **WHEN** `oshbx plugins list` or `oshbx plugins some-directory` runs
- **THEN** oshbx prints the usage to stderr and exits with status 1

#### Scenario: No name

- **WHEN** `oshbx plugins enable` or `oshbx plugins disable` runs without a name, or with an option where a name goes
- **THEN** oshbx prints the usage to stderr and exits with status 1
