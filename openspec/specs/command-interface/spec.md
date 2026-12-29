# command-interface Specification

## Purpose

The words on the oshbx command line and the exit status of each run.
A word is a command, a harness, or a directory.

## Requirements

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
It SHALL then run the default harness there.
When that word is no directory either, oshbx SHALL say that it's no command,
print the usage to stderr and exit with status 1.

#### Scenario: A path

- **WHEN** `oshbx ../other` runs and `../other` is a directory in a repository
- **THEN** the default harness runs for the repository that contains `../other`

#### Scenario: A word that is no command

- **WHEN** `oshbx pul` runs and no directory `pul` is there
- **THEN** oshbx says that `pul` is no command of oshbx, prints the usage to stderr and exits with status 1

### Requirement: Directory resolution

`[dir]` SHALL resolve to the top level of its git repository. oshbx syncs the whole repository,
and the harness starts with the directory the user named as its working directory.

#### Scenario: Run from a subdirectory

- **WHEN** `oshbx` runs in `pkg/sub` of a repository
- **THEN** oshbx syncs the whole repository and the harness starts in the sandbox's copy of `pkg/sub`

### Requirement: Version

`oshbx -v` and `oshbx --version` SHALL print `oshbx <version>` to stdout and exit with status 0.
They SHALL work without a configuration file and outside any repository.
A release archive SHALL report the tag filled in by `git archive`;
a git checkout SHALL report `git describe --always --dirty` from oshbx's own repository,
or `unknown` when neither is available.
Any word after `-v` or `--version` SHALL print the usage to stderr and exit with status 1.

#### Scenario: Version from a checkout

- **WHEN** `oshbx --version` or `oshbx -v` runs from a git checkout without a configuration file
  and outside any repository
- **THEN** it prints `oshbx <version>` to stdout and exits with status 0

#### Scenario: Version from a release archive

- **WHEN** `oshbx --version` runs from a `git archive` extract of an annotated tag, with no `.git`
- **THEN** it prints `oshbx <tag>` to stdout and exits with status 0

#### Scenario: A word after version

- **WHEN** `oshbx --version extra` or `oshbx push --version` runs
- **THEN** oshbx prints the usage to stderr and exits with status 1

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

### Requirement: The with option

`--with PATH`, or `-w PATH`, SHALL name a path of the project that the push sends although git ignores it,
or a pattern in quotes for such paths.
It SHALL be repeatable, and each PATH SHALL be relative to the directory oshbx runs in.

#### Scenario: Repeatable

- **WHEN** `oshbx push --with .env --with secrets` runs
- **THEN** the push sends both paths

#### Scenario: A pattern

- **WHEN** `oshbx --with 'secrets/*.pem' claude` runs in a repository that ignores `secrets/`
- **THEN** the push before the harness sends the files of `secrets` that end in `.pem`,
  and the `claude` harness runs for that repository

#### Scenario: Before the words of a session

- **WHEN** `oshbx --with .env claude` runs in a repository
- **THEN** the push before the harness sends `.env`, and the `claude` harness runs for that repository

#### Scenario: Relative to where oshbx runs

- **WHEN** `oshbx push --with local.env` runs in `pkg` of a repository, which ignores `pkg/local.env`
- **THEN** the push sends `pkg/local.env`, at that path in the sandbox's checkout

### Requirement: The words of the plugins command

`plugins` SHALL take nothing, `enable`, `disable` or `wants` with one name or more, a group alone,
or a group with `default` and one name.
The one option is `--yes`, which `enable` SHALL take before its names.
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

### Requirement: The harness word

The first word, when it's not a command, SHALL name a harness that is on.
That harness runs for this session.

#### Scenario: A harness on the command line

- **WHEN** `oshbx claude` runs and the `claude` harness is on
- **THEN** a session of the `claude` harness starts for the current directory

### Requirement: Command names win over harnesses

oshbx SHALL refuse, before anything runs, a plugin whose name is a command name, `sync` or a group.
The lock of a session of a harness with such a name would be the lock of every sync of its repository.
The name would also be a word of `oshbx plugins`.

#### Scenario: A plugin named like a command

- **WHEN** the plugins folder contains a directory named `pull`
- **THEN** oshbx stops, names the directory, and runs nothing

#### Scenario: A plugin named sync

- **WHEN** the plugins folder contains a directory named `sync`
- **THEN** oshbx stops, names the directory, and runs nothing

#### Scenario: A plugin named as a group

- **WHEN** the plugins folder contains a directory named `harness`
- **THEN** oshbx stops, names the directory, and runs nothing

### Requirement: A harness before a directory

When the first word is both a harness that is on and the name of a directory, oshbx SHALL run the harness.
Writing the directory as a path, `./claude`, names the directory.

#### Scenario: The harness runs

- **WHEN** `oshbx claude` runs, the `claude` harness is on,
  and the current directory contains a directory named `claude`
- **THEN** the harness runs

#### Scenario: The directory on the command line

- **WHEN** `oshbx ./claude` runs in the same situation
- **THEN** the default harness runs for the repository that contains that directory

### Requirement: The exit status of a session

A session SHALL exit with the status its harness exited with, after its pull at exit.

#### Scenario: The harness fails

- **WHEN** the harness exits with status 3
- **THEN** the pull at exit runs and oshbx exits with status 3

### Requirement: Where each option goes

`--force` SHALL go after `pull` alone, `--state` after `prune` alone and after `discard` alone,
and `-v` or `--version` alone.
`--yes` SHALL go after `plugins enable` alone and before its names.
`--with PATH` or `-w PATH`, repeatable, SHALL come after `push` alone and before the words of a session.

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

When the first word is the name of a harness that is off, and no directory of that name is there, oshbx SHALL say so.
The message is that the harness is off.
It SHALL give `oshbx plugins enable` with that name.
It SHALL not take the word as a directory.
When the first word is a plugin that is on and no harness, and no such directory is there, oshbx SHALL say so.
The message is that a session doesn't start.
Both SHALL print the usage to stderr and exit with status 1, and no session SHALL start.

#### Scenario: A harness that is off

- **WHEN** `oshbx codex` runs with `codex` off, `harness=opencode`, and no directory `codex` in the repository
- **THEN** oshbx says that `codex` is off and to run `oshbx plugins enable codex`.
  It prints the usage to stderr and exits with status 1.

#### Scenario: A plugin that is no harness

- **WHEN** `oshbx mise` runs with `mise` on and no directory `mise` in the repository
- **THEN** oshbx says that `mise` doesn't start a session and prints the usage to stderr, with status 1
