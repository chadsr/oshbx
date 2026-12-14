# command-interface Specification

## Purpose

The words on the oshbx command line: which are commands, which name an agent, which name a directory, and how each run ends.

## Requirements

### Requirement: Command set

oshbx SHALL offer these commands: a session, `oshbx [dir]` or `oshbx <agent> [dir]`; `push`, `pull`, `pull --force`, `stop`, `rebuild` and `discard`, each with `[dir]`; and `prune`, `setup`, `ls`, `halt` and `diagnose`, without one.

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

An option SHALL print the usage to stderr and exit with status 1. The options oshbx accepts are `--force`, after `pull` alone, `--volumes`, after `prune` alone, and `-v` or `--version`, alone. The usage SHALL name every command, with `pull --force` and `prune --volumes` apart. `ls`, `halt`, `prune`, `setup` and `diagnose` SHALL take no word after them, and no command a second directory.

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

### Requirement: The agent word

The first word, when it is not a command, SHALL name an agent that is on. That agent runs for this session.

#### Scenario: An agent is named

- **WHEN** `oshbx claude` runs and the `claude` agent is on
- **THEN** a session of the `claude` agent starts for the current directory

### Requirement: A word that names no agent is a directory

When the first word is neither a command nor an agent that is on, oshbx SHALL take it as the directory and run the default agent there.

#### Scenario: A path

- **WHEN** `oshbx ../other` runs and `../other` is a directory in a repository
- **THEN** the default agent runs for the repository that contains `../other`

### Requirement: Command names win over agents

oshbx SHALL refuse, before anything runs, an agent directory whose name is a command name, or `sync`: the lock of a session of that agent would be the lock of every sync of its repository.

#### Scenario: An agent named like a command

- **WHEN** the agents folder holds a directory named `pull`
- **THEN** oshbx stops, names the directory, and runs nothing

#### Scenario: An agent named sync

- **WHEN** the agents folder holds a directory named `sync`
- **THEN** oshbx stops, names the directory, and runs nothing

### Requirement: An agent wins over a directory

When the first word is both an agent that is on and the name of a directory, oshbx SHALL run the agent. Writing the directory as a path, `./claude`, names the directory.

#### Scenario: The agent runs

- **WHEN** `oshbx claude` runs, the `claude` agent is on, and the current directory holds a directory named `claude`
- **THEN** the agent runs

#### Scenario: The directory is opened

- **WHEN** `oshbx ./claude` runs in the same situation
- **THEN** the default agent runs for the repository that contains that directory

### Requirement: Directory resolution

`[dir]` SHALL resolve to the top level of its git repository. The whole repository is synced, and the agent starts with the directory the user named as its working directory.

#### Scenario: Run from a subdirectory

- **WHEN** `oshbx` runs in `pkg/sub` of a repository
- **THEN** the whole repository is synced and the agent starts in the sandbox's copy of `pkg/sub`

### Requirement: Session exit status

A session SHALL exit with the status its agent exited with, after its pull at exit.

#### Scenario: The agent fails

- **WHEN** the agent exits with status 3
- **THEN** the pull at exit runs and oshbx exits with status 3

### Requirement: Version

`oshbx -v` and `oshbx --version` SHALL print `oshbx <version>` to stdout and exit with status 0, with no configuration and outside any repository. A release archive SHALL report the tag filled in by `git archive`; a git checkout SHALL report `git describe --always --dirty` from oshbx's own repository, or `unknown` when neither is available. Any word after `-v` or `--version` SHALL print the usage to stderr and exit with status 1.

#### Scenario: Version from a checkout

- **WHEN** `oshbx --version` or `oshbx -v` runs from a git checkout with no configuration and outside any repository
- **THEN** it prints `oshbx <version>` to stdout and exits with status 0

#### Scenario: Version from a release archive

- **WHEN** `oshbx --version` runs from a `git archive` extract of an annotated tag, with no `.git`
- **THEN** it prints `oshbx <tag>` to stdout and exits with status 0

#### Scenario: A word after version

- **WHEN** `oshbx --version extra` or `oshbx push --version` runs
- **THEN** the usage is printed to stderr and the exit status is 1
