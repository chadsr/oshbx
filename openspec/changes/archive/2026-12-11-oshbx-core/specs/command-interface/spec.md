# command-interface Specification (Delta)

## Purpose

The words on the oshbx command line and the exit status of each run.
A word is a command, an agent, or a directory.

## ADDED Requirements

### Requirement: Command set

oshbx SHALL offer these commands: a session, `oshbx [dir]` or `oshbx <agent> [dir]`; `push`, `pull`, `pull --force`,
`stop`, `rebuild` and `discard`, each with `[dir]`; and `setup`, `ls`, `halt` and `diagnose`, without one.

#### Scenario: A repository command without a directory

- **WHEN** `oshbx push` runs without a directory
- **THEN** it acts on the repository that contains the current directory

#### Scenario: A repository command with a directory

- **WHEN** `oshbx push ../other` runs
- **THEN** it acts on the repository that contains `../other`

#### Scenario: A command outside any repository

- **WHEN** `oshbx ls`, `oshbx halt`, `oshbx setup` or `oshbx diagnose` runs outside any git repository
- **THEN** the command runs without resolving a directory

### Requirement: Usage

An option SHALL print the usage to stderr and exit with status 1.
The one option oshbx accepts is `--force`, after `pull` alone.
The usage SHALL name every command, with `pull --force` apart.
`ls`, `halt`, `setup` and `diagnose` SHALL take no word after them, and no command a second directory.

#### Scenario: An option elsewhere

- **WHEN** `oshbx --force` or `oshbx push --force` runs
- **THEN** oshbx prints the usage to stderr and exits with status 1

#### Scenario: oshbx through a link

- **WHEN** oshbx runs through a link to its file, or through a link to such a link
- **THEN** it finds its libraries and answers as it does from the checkout itself

#### Scenario: An extra word

- **WHEN** a word follows `oshbx ls`, or a second one follows a command with `[dir]`
- **THEN** oshbx prints the usage to stderr and exits with status 1

### Requirement: The agent word

The first word, when it's not a command, SHALL name an agent that is on.
That agent runs for this session.

#### Scenario: An agent on the command line

- **WHEN** `oshbx claude` runs and the `claude` agent is on
- **THEN** a session of the `claude` agent starts for the current directory

### Requirement: A word that isn't a command or an agent is a directory

When the first word doesn't match a command and matches no agent that is on, oshbx SHALL take it as the directory.
It SHALL run the default agent there.

#### Scenario: A path

- **WHEN** `oshbx ../other` runs and `../other` is a directory in a repository
- **THEN** the default agent runs for the repository that contains `../other`

### Requirement: Command names win over agents

oshbx SHALL refuse, before anything runs, an agent directory whose name is a command name, or `sync`.
The lock of a session of that agent would be the lock of every sync of its repository.

#### Scenario: An agent named like a command

- **WHEN** the agents folder contains a directory named `pull`
- **THEN** oshbx stops, names the directory, and runs nothing

#### Scenario: An agent named sync

- **WHEN** the agents folder contains a directory named `sync`
- **THEN** oshbx stops, names the directory, and runs nothing

### Requirement: An agent before a directory

When the first word is both an agent that is on and the name of a directory, oshbx SHALL run the agent.
Writing the directory as a path, `./claude`, names the directory.

#### Scenario: The agent runs

- **WHEN** `oshbx claude` runs, the `claude` agent is on, and the current directory contains a directory named `claude`
- **THEN** the agent runs

#### Scenario: The directory on the command line

- **WHEN** `oshbx ./claude` runs in the same situation
- **THEN** the default agent runs for the repository that contains that directory

### Requirement: Directory resolution

`[dir]` SHALL resolve to the top level of its git repository. oshbx syncs the whole repository,
and the agent starts with the directory the user named as its working directory.

#### Scenario: Run from a subdirectory

- **WHEN** `oshbx` runs in `pkg/sub` of a repository
- **THEN** oshbx syncs the whole repository and the agent starts in the sandbox's copy of `pkg/sub`

### Requirement: Session exit status

A session SHALL exit with the status its agent exited with, after its pull at exit.

#### Scenario: The agent fails

- **WHEN** the agent exits with status 3
- **THEN** the pull at exit runs and oshbx exits with status 3
