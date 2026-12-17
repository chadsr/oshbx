# Spec Delta

## MODIFIED Requirements

### Requirement: Usage

An option SHALL print the usage to stderr and exit with status 1.
The options oshbx accepts are `--force`, after `pull` alone, `--volumes`, after `prune` alone, `-v` or `--version`,
alone, and `--with PATH` or `-w PATH`, repeatable, after `push` alone and before the words of a session.
The usage SHALL name every command, with `pull --force`, `prune --volumes` and `--with PATH` apart.
`ls`, `halt`, `prune`, `setup` and `diagnose` SHALL take no word after them, and no command a second directory.

#### Scenario: The option of prune

- **WHEN** `oshbx prune --volumes` runs
- **THEN** oshbx prunes the sandboxes with their volumes

#### Scenario: An option elsewhere

- **WHEN** `oshbx --force`, `oshbx push --force`, `oshbx --volumes`, `oshbx push --volumes`, `oshbx pull --with .env`,
  `oshbx claude --with .env`, `oshbx --with .env push` or `oshbx --with` runs
- **THEN** oshbx prints the usage to stderr and exits with status 1

#### Scenario: oshbx through a link

- **WHEN** oshbx runs through a link to its file, or through a link to such a link
- **THEN** it finds its libraries and answers as it does from the checkout itself

#### Scenario: An extra word

- **WHEN** a word follows `oshbx ls` or `oshbx prune --volumes`, or a second one follows a command with `[dir]`
- **THEN** oshbx prints the usage to stderr and exits with status 1

## ADDED Requirements

### Requirement: The with option

`--with PATH`, or `-w PATH`, SHALL name a path of the project that the push sends although git ignores it,
or a pattern in quotes for such paths.
It SHALL be repeatable, and each PATH SHALL be relative to the directory oshbx runs in.

#### Scenario: Repeatable

- **WHEN** `oshbx push --with .env --with secrets` runs
- **THEN** the push sends both paths

#### Scenario: A pattern

- **WHEN** `oshbx --with 'secrets/*.pem' claude` runs in a repository that ignores `secrets/`
- **THEN** the push before the agent sends the files of `secrets` that end in `.pem`,
  and the `claude` agent runs for that repository

#### Scenario: Before the words of a session

- **WHEN** `oshbx --with .env claude` runs in a repository
- **THEN** the push before the agent sends `.env`, and the `claude` agent runs for that repository

#### Scenario: Relative to where oshbx runs

- **WHEN** `oshbx push --with local.env` runs in `pkg` of a repository, which ignores `pkg/local.env`
- **THEN** the push sends `pkg/local.env`, at that path in the sandbox's checkout
