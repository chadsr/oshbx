# Spec Delta

## MODIFIED Requirements

### Requirement: Usage

An option SHALL print the usage to stderr and exit with status 1.
The options oshbx accepts are `--force`, after `pull` alone, `--state`, after `prune` alone, `-v` or `--version`, alone,
and `--with PATH` or `-w PATH`, repeatable, after `push` alone and before the words of a session.
The usage SHALL name every command, with `pull --force`, `prune --state` and `--with PATH` apart.
`ls`, `halt`, `prune`, `setup` and `diagnose` SHALL take no word after them, and no command a second directory.

#### Scenario: The option of prune

- **WHEN** `oshbx prune --state` runs
- **THEN** oshbx prunes the sandboxes with their saved state

#### Scenario: An option elsewhere

- **WHEN** `oshbx --force`, `oshbx push --force`, `oshbx --state`, `oshbx push --state`, `oshbx pull --with .env`,
  `oshbx claude --with .env`, `oshbx --with .env push` or `oshbx --with` runs
- **THEN** oshbx prints the usage to stderr and exits with status 1

#### Scenario: An option that is gone

- **WHEN** `oshbx prune --volumes` runs
- **THEN** oshbx prints the usage to stderr and exits with status 1

#### Scenario: oshbx through a link

- **WHEN** oshbx runs through a link to its file, or through a link to such a link
- **THEN** it finds its libraries and answers as it does from the checkout itself

#### Scenario: An extra word

- **WHEN** a word follows `oshbx ls` or `oshbx prune --state`, or a second one follows a command with `[dir]`
- **THEN** oshbx prints the usage to stderr and exits with status 1
