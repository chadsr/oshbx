# Spec Delta

## ADDED Requirements

### Requirement: Where each option goes

`--force` SHALL go after `pull` alone, and `--state` after `prune` alone and after `discard` alone.
`-v` or `--version` SHALL go alone.
`--yes` SHALL go after `plugins enable` alone and before its names.
`--with PATH` or `-w PATH`, repeatable, SHALL go after `push` alone and before the words of a session.

#### Scenario: The option where it goes

- **WHEN** `oshbx pull --force`, `oshbx prune --state`, `oshbx discard --state`,
  `oshbx -v` or `oshbx push --with .env` runs
- **THEN** oshbx doesn't print the usage for the option

### Requirement: The usage of one command

The usage SHALL have a line for each command, as `oshbx plugins enable NAME...`,
and SHALL name `-v` and `--version` in its first line.
When the words of one command are wrong, oshbx SHALL print the line of that command first.
`help` is a command: `oshbx help` SHALL print the usage to stdout and exit with status 0.

#### Scenario: help

- **WHEN** `oshbx help` runs in a repository with a directory `help`
- **THEN** oshbx prints the usage to stdout and exits with status 0, and no session starts

#### Scenario: The line of a command

- **WHEN** `oshbx plugins enable` runs without a name
- **THEN** the first line on stderr is the usage of `plugins enable NAME...`, and the exit status is 1

### Requirement: A harness that is off

When the first word is a harness that is off, and no directory of that name is there, oshbx SHALL say that it is off.
It SHALL also give `oshbx plugins enable` with that name.
It SHALL not take the word as a directory.
The first word can also be a plugin that is on and no harness.
When no directory of that name is there, oshbx SHALL say that it doesn't start a session.
Both SHALL print the usage to stderr and exit with status 1, and no session SHALL start.

#### Scenario: A harness that is off

- **WHEN** `oshbx codex` runs with `codex` off, `harness=opencode`, and no directory `codex` in the repository
- **THEN** oshbx says that `codex` is off and to run `oshbx plugins enable codex`.
  It prints the usage to stderr and exits with status 1

#### Scenario: A plugin that is no harness

- **WHEN** `oshbx mise` runs with `mise` on and no directory `mise` in the repository
- **THEN** oshbx says that `mise` doesn't start a session and prints the usage to stderr, with status 1

## MODIFIED Requirements

### Requirement: Command set

oshbx SHALL offer these commands: a session, `oshbx [dir]` or `oshbx <harness> [dir]`; `push`, `pull`, `pull --force`,
`stop`, `rebuild`, `discard` and `discard --state`, each with `[dir]`; and `prune`, `setup`, `ls`, `halt`, `diagnose`,
`help` and `plugins`, without one.
`plugins` SHALL take the words that `The words of the plugins command` names, and none of them a directory.
`completion bash`, `completion zsh` and `completion fish` SHALL be commands too.

#### Scenario: A repository command without a directory

- **WHEN** `oshbx push` runs without a directory
- **THEN** it acts on the repository that contains the current directory

#### Scenario: A repository command with a directory

- **WHEN** `oshbx push ../other` runs
- **THEN** it acts on the repository that contains `../other`

#### Scenario: A command outside any repository

- **WHEN** `oshbx ls`, `oshbx halt`, `oshbx prune`, `oshbx setup`, `oshbx diagnose`, `oshbx plugins`,
  `oshbx plugins enable <name>`, `oshbx plugins harness`
  or `oshbx plugins harness default <name>` runs outside any git repository
- **THEN** the command runs without resolving a directory

#### Scenario: help beside a directory of that name

- **WHEN** `oshbx help` runs where a directory `help` is
- **THEN** oshbx prints the usage and doesn't take `help` as the directory

### Requirement: Usage

An option SHALL print the usage to stderr and exit with status 1.
The options oshbx accepts SHALL be `--force`, `--state`, `-v`, `--version`, `--yes`, `--with` and `-w`,
each where "Where each option goes" says.
The usage SHALL name every command, with `pull --force`, `prune --state`, `discard --state`,
`plugins enable --yes` and `--with PATH` apart.
`ls`, `halt`, `prune`, `setup`, `diagnose` and `help` SHALL take no word after them, and no command a second directory.

#### Scenario: The option of prune

- **WHEN** `oshbx prune --state` runs
- **THEN** oshbx prunes the sandboxes with their saved state

#### Scenario: The option of discard

- **WHEN** `oshbx discard --state` runs
- **THEN** oshbx forgets the sandbox with its saved state

#### Scenario: An option elsewhere

- **WHEN** `oshbx --force`, `oshbx push --force`, `oshbx --state`, `oshbx push --state`, `oshbx pull --with .env`,
  `oshbx claude --with .env`, `oshbx --with .env push` or `oshbx --with` runs
- **THEN** oshbx prints the usage to stderr and exits with status 1

#### Scenario: The option somewhere else

- **WHEN** `oshbx plugins disable --yes docker`,
  `oshbx plugins enable docker --yes` or `oshbx discard ../other --state` runs
- **THEN** oshbx prints the usage to stderr and exits with status 1

#### Scenario: An option that is gone

- **WHEN** `oshbx prune --volumes` runs
- **THEN** oshbx prints the usage to stderr and exits with status 1

#### Scenario: oshbx through a link

- **WHEN** oshbx runs through a link to its file, or through a link to such a link
- **THEN** it finds its libraries and answers as it does from the checkout itself

#### Scenario: An extra word

- **WHEN** a word follows `oshbx ls`, `oshbx help` or `oshbx prune --state`,
  or a second one follows a command with `[dir]`
- **THEN** oshbx prints the usage to stderr and exits with status 1

### Requirement: A word that isn't a command or a harness is a directory

When the first word doesn't match a command and matches no harness that is on, oshbx SHALL take it as the directory.
It SHALL run the default harness there.
When that word is no directory either, oshbx SHALL say that it's no command,
print the usage to stderr and exit with status 1.

#### Scenario: A path

- **WHEN** `oshbx ../other` runs and `../other` is a directory in a repository
- **THEN** the default harness runs for the repository that contains `../other`

#### Scenario: A word that is no command

- **WHEN** `oshbx pul` runs and no directory `pul` is there
- **THEN** oshbx says that `pul` is no command of oshbx, prints the usage to stderr and exits with status 1

### Requirement: The words of the plugins command

`plugins` SHALL take nothing, `enable`, `disable` or `wants` with one name or more, a group alone,
or a group with `default` and one name.
It SHALL take no option but `--yes`, which `enable` SHALL take before its names.
Any other word, a missing name, a third word or another option SHALL print the usage to stderr and exit with status 1.

#### Scenario: A word that is no subcommand

- **WHEN** `oshbx plugins list` or `oshbx plugins some-directory` runs
- **THEN** oshbx prints the usage to stderr and exits with status 1

#### Scenario: No name

- **WHEN** `oshbx plugins enable`, `oshbx plugins disable`,
  `oshbx plugins wants` or `oshbx plugins harness default` runs without a name, or with an option where a name goes
- **THEN** oshbx prints the usage to stderr and exits with status 1

#### Scenario: A third word

- **WHEN** `oshbx plugins harness default claude extra` runs
- **THEN** oshbx prints the usage to stderr and exits with status 1

#### Scenario: The option of enable

- **WHEN** `oshbx plugins enable --yes mise` runs
- **THEN** oshbx takes it as `oshbx plugins enable mise` and doesn't ask

#### Scenario: The wants of plugins

- **WHEN** `oshbx plugins wants mise docker-mcp` runs
- **THEN** oshbx prints what each asks for and exits with status 0
