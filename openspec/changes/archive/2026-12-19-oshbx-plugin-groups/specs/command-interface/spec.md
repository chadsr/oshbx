# Spec Delta

## ADDED Requirements

### Requirement: The harness word

The first word, when it's not a command, SHALL name a harness that is on.
That harness runs for this session.

#### Scenario: A harness on the command line

- **WHEN** `oshbx claude` runs and the `claude` harness is on
- **THEN** a session of the `claude` harness starts for the current directory

### Requirement: Command names win over harnesses

oshbx SHALL refuse, before anything runs, a plugin whose name is a command name, `sync` or a group.
The lock of a session of a harness with such a name would be the lock of every sync of its repository.
Such a name would also be a word of `oshbx plugins`.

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

## MODIFIED Requirements

### Requirement: Command set

oshbx SHALL offer these commands: a session, `oshbx [dir]` or `oshbx <harness> [dir]`; `push`, `pull`, `pull --force`,
`stop`, `rebuild` and `discard`, each with `[dir]`; and `prune`, `setup`, `ls`, `halt`, `diagnose` and `plugins`,
without one.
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

### Requirement: A word that isn't a command or a harness is a directory

When the first word doesn't match a command and matches no harness that is on, oshbx SHALL take it as the directory.
The default harness SHALL run there.

#### Scenario: A path

- **WHEN** `oshbx ../other` runs and `../other` is a directory in a repository
- **THEN** the default harness runs for the repository that contains `../other`

### Requirement: Directory resolution

`[dir]` SHALL resolve to the top level of its git repository. oshbx syncs the whole repository,
and the harness starts with the directory the user named as its working directory.

#### Scenario: Run from a subdirectory

- **WHEN** `oshbx` runs in `pkg/sub` of a repository
- **THEN** oshbx syncs the whole repository and the harness starts in the sandbox's copy of `pkg/sub`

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

`plugins` SHALL take nothing, `enable` or `disable` with one name or more, a group alone,
or a group with `default` and one name, and no option.
Any other word, a missing name, a third word or an option SHALL print the usage to stderr and exit with status 1.

#### Scenario: A word that is no subcommand

- **WHEN** `oshbx plugins list` or `oshbx plugins some-directory` runs
- **THEN** oshbx prints the usage to stderr and exits with status 1

#### Scenario: No name

- **WHEN** `oshbx plugins enable`, `oshbx plugins disable` or `oshbx plugins harness default` runs without a name,
  or with an option where a name goes
- **THEN** oshbx prints the usage to stderr and exits with status 1

#### Scenario: A third word

- **WHEN** `oshbx plugins harness default claude extra` runs
- **THEN** oshbx prints the usage to stderr and exits with status 1

## RENAMED Requirements

- FROM: `### Requirement: A word that isn't a command or an agent is a directory`
- TO: `### Requirement: A word that isn't a command or a harness is a directory`

## REMOVED Requirements

### Requirement: The agent word

**Reason**: The word is that of a harness, the plugin that runs an agent.
**Migration**: None.
`The harness word` says the same.

### Requirement: Command names win over agents

**Reason**: Every extension is one plugin, so the rule is one for all of them,
and the names of the groups are words of `oshbx plugins`.
**Migration**: None.
`Command names win over harnesses` says it.

### Requirement: An agent before a directory

**Reason**: The word is that of a harness.
**Migration**: None.
`A harness before a directory` says the same.

### Requirement: Session exit status

**Reason**: Its scenario says agent where it means the harness.
**Migration**: None.
`The exit status of a session` says the same.
