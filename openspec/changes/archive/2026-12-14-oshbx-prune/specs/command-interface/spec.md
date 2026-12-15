## MODIFIED Requirements

### Requirement: Command set

oshbx SHALL offer these commands: a session, `oshbx [dir]` or `oshbx <agent> [dir]`; `push`, `pull`, `pull --force`,
`stop`, `rebuild` and `discard`, each with `[dir]`; and `prune`, `setup`, `ls`, `halt` and `diagnose`, without one.

#### Scenario: A repository command without a directory

- **WHEN** `oshbx push` runs with no directory
- **THEN** it acts on the repository that contains the current directory

#### Scenario: A repository command with a directory

- **WHEN** `oshbx push ../other` runs
- **THEN** it acts on the repository that contains `../other`

#### Scenario: A command that needs no repository

- **WHEN** `oshbx ls`, `oshbx halt`, `oshbx prune`, `oshbx setup` or `oshbx diagnose` runs outside any git repository
- **THEN** the command runs and no directory is resolved

### Requirement: Usage

An option SHALL print the usage to stderr and exit with status 1.
The options oshbx accepts are `--force`, after `pull` alone, `--volumes`, after `prune` alone, and `-v` or `--version`,
alone.
The usage SHALL name every command, with `pull --force` and `prune --volumes` apart.
`ls`, `halt`, `prune`, `setup` and `diagnose` SHALL take no word after them, and no command a second directory.

#### Scenario: The option of prune

- **WHEN** `oshbx prune --volumes` runs
- **THEN** the sandboxes are pruned with their volumes

#### Scenario: An option elsewhere

- **WHEN** `oshbx --force`, `oshbx push --force`, `oshbx --volumes` or `oshbx push --volumes` runs
- **THEN** the usage is printed to stderr and the exit status is 1

#### Scenario: oshbx through a link

- **WHEN** oshbx runs through a link to its file, or through a link to such a link
- **THEN** it finds its libraries and answers as it does from the checkout itself

#### Scenario: A word too many

- **WHEN** `oshbx ls` or `oshbx prune --volumes` is given a word, or a command with `[dir]` a second one
- **THEN** the usage is printed to stderr and the exit status is 1
