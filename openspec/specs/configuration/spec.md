# configuration Specification

## Purpose

The one folder oshbx reads to know what's on.
This document covers what oshbx checks there and how it chooses the agent of a run,
and how every location oshbx uses resolves through the XDG variables.

## Requirements

### Requirement: One configuration folder

oshbx SHALL read its configuration from `${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/` and from nowhere else:
an optional `config` file, and the directories `agents/`, `plugins/` and `bases/`.
Each directory in them is one agent, plugin, or base.
`oshbx.with` is the one exception, a setting of one repository:
oshbx SHALL read it from the local git configuration of that repository alone.

#### Scenario: What's on

- **WHEN** the folder holds `agents/opencode` and `plugins/mise`
- **THEN** the `opencode` agent and the `mise` plugin are on.
  The others are off

### Requirement: Every directory is on

Every directory of `agents/` and `plugins/` SHALL be on,
in name order. oshbx SHALL have no command that turns one on or off.

#### Scenario: Turned off by removal

- **WHEN** a user removes a directory from `plugins/`
- **THEN** the next run doesn't load that plugin

#### Scenario: Name order

- **WHEN** the plugins `b` and `a` are on
- **THEN** the hooks of `a` run before those of `b`

### Requirement: oshbx never writes there

oshbx SHALL NOT create, change or remove anything in the configuration folder.
What's in it, and how it got there, is the user's business.

#### Scenario: A setup and a session

- **WHEN** `oshbx setup` and then a session complete
- **THEN** the configuration folder contains the same files as before, unchanged

### Requirement: Checks on names and files

A directory name SHALL match `^[a-z][a-z0-9-]*$`.
A directory of `agents/` SHALL hold a `plugin.sh`,
and a directory of `plugins/` SHALL contain at least one of `plugin.sh`, `image/`,
`network.yaml` or `sandbox.sh`. oshbx SHALL stop, before anything runs, and say what fails.

#### Scenario: A name that is not allowed

- **WHEN** `plugins/` holds a directory named `My_Tool`
- **THEN** oshbx stops, names the directory, and states the rule

#### Scenario: No plugin file

- **WHEN** an agent directory doesn't contain a `plugin.sh`
- **THEN** oshbx stops and names the directory

### Requirement: A link without a target

A directory of `agents/` or `plugins/` that is a link to a path that no longer exists SHALL stop oshbx,
which gives the link.

#### Scenario: A dangling link

- **WHEN** `plugins/mise` links to a path that doesn't exist
- **THEN** oshbx stops and names `plugins/mise`

### Requirement: The config file

`config` SHALL hold `key=value` lines, one setting per line.
Blanks and a comment may follow a value.
The settings are `agent` (the default agent), `base`
(the base image, falling back to bundled `bases/` when absent from the configuration folder),
`from` (prebuilt image or rootfs archive), and `template` (OpenShell template).
`from` and `template` SHALL NOT both have a value.
No file means no setting.

#### Scenario: A default agent

- **WHEN** `config` holds `agent=claude` and the `claude` agent is on
- **THEN** a session without an agent word runs the `claude` agent

#### Scenario: A comment after the value

- **WHEN** `config` holds `agent=claude # the agent to run`
- **THEN** a session without an agent word runs the `claude` agent

### Requirement: An unknown setting stops oshbx

oshbx SHALL stop, and give the setting and the file, on a line of `config` whose key it doesn't know.

#### Scenario: A misspelt setting

- **WHEN** `config` holds `aget=claude`
- **THEN** oshbx stops and names `aget` in `config`

### Requirement: The agent named in config

The agent for a session without an agent word SHALL be the one `agent=` names.
When its value is an agent that is not on, oshbx SHALL stop and say so.

#### Scenario: Named and on

- **WHEN** `agent=opencode` and two agents are on
- **THEN** `oshbx` runs the `opencode` agent

#### Scenario: Named and not on

- **WHEN** `agent=claude` and the `claude` agent isn't on
- **THEN** oshbx stops and says that the `claude` agent isn't on

### Requirement: The one agent on

Without `agent=`, the agent for a session SHALL be the one agent that is on, when there is one.

#### Scenario: One agent on

- **WHEN** `config` has no `agent=` line and `agents/opencode` alone is on
- **THEN** `oshbx` runs the `opencode` agent

### Requirement: Without an agent

When two agents or more are on and `agent=` gives none,
a session or a `rebuild` SHALL stop and list the agents that are on, each with its `oshbx <name>` form.
With none on, oshbx SHALL name the agents folder.

#### Scenario: Agents without a setting

- **WHEN** `oshbx` runs, the agents `claude` and `opencode` are on, and `config` names neither
- **THEN** oshbx stops and prints `oshbx claude` and `oshbx opencode`

#### Scenario: None on

- **WHEN** `oshbx` runs and no agent is on
- **THEN** oshbx stops and names the agents folder

### Requirement: Commands without an agent

`pull`, `push`, `stop`, `discard`, `prune`, `setup`, `ls` and `halt` SHALL run without an agent on.

#### Scenario: A stop with no agent

- **WHEN** `oshbx stop` runs and no agent is on
- **THEN** the stop runs

### Requirement: Locations resolve through the XDG variables

Every XDG location SHALL resolve as `${XDG_<KIND>_HOME:-$HOME/<default>}`:
the oshbx folder and OpenShell's `profiles/` under the configuration home,
and `oshbx-sync/` under the state home. oshbx SHALL NOT write out a host path that an XDG variable covers.

#### Scenario: Variables set away from the defaults

- **WHEN** `XDG_CONFIG_HOME` and `XDG_STATE_HOME` point away from their defaults
- **THEN** oshbx reads its configuration and writes its state there and nowhere else

#### Scenario: Variables unset

- **WHEN** `XDG_CONFIG_HOME` and `XDG_STATE_HOME` are unset
- **THEN** oshbx uses `$HOME/.config` and `$HOME/.local/state`

#### Scenario: The test suite checks it

- **WHEN** the test suite runs
- **THEN** it fails on `$HOME/.config`, `$HOME/.cache`,
  `$HOME/.local/share` or `$HOME/.local/state` written in the core, an agent or a plugin otherwise than in the fallback

### Requirement: Fixed host paths

The scratch folder, `${TMPDIR:-/tmp}/oshbx`, has no XDG variable, and its path SHALL not change,
because a failed pull can leave recovery copies there.
The skills folder, `$HOME/.agents/skills`, has no XDG variable either, and its path SHALL not change as well.
Agents share that folder by convention.

#### Scenario: A scratch folder elsewhere

- **WHEN** `TMPDIR` has a value
- **THEN** oshbx keeps its scratch files under `$TMPDIR/oshbx`

### Requirement: Globals for plugins

oshbx SHALL define the configuration folder and the state folder once,
and plugins SHALL read them as globals and not spell out a home path: `OSHBX_CFG`, `STATE_DIR`,
and `OPENSHELL_CFG` for OpenShell's configuration root.

#### Scenario: A plugin finds the state folder

- **WHEN** a plugin reads `STATE_DIR` in a hook
- **THEN** it's the resolved `oshbx-sync` folder, wherever the XDG variables point

### Requirement: The paths a repository's pushes send

The local git configuration of a repository SHALL hold the paths that every push of it sends although git ignores them,
as `oshbx.with`, one path a value.
Each path SHALL be relative to the top level of the repository and inside it,
or a pattern that `push` reads. oshbx SHALL read the setting and SHALL NOT write it.

#### Scenario: Several paths

- **WHEN** the local git configuration of a repository holds `oshbx.with` twice
- **THEN** every push of that repository sends both paths

#### Scenario: Local alone

- **WHEN** the global git configuration holds `oshbx.with`, and the local configuration of the repository doesn't
- **THEN** a push sends nothing for it

#### Scenario: Relative to the top level

- **WHEN** `oshbx.with` names `.env`, and a push runs from `pkg` of the repository
- **THEN** the push sends `.env` at the top level of the repository, at that path in the sandbox's checkout

#### Scenario: The repository itself

- **WHEN** `oshbx.with` names `.`
- **THEN** a push stops before an upload, with `.` in its message and with the command that takes it out of `oshbx.with`

#### Scenario: A pattern

- **WHEN** `oshbx.with` names `secrets/*.pem`, and a file that git ignores appears under it after that
- **THEN** the next push sends that file

#### Scenario: oshbx leaves the configuration alone

- **WHEN** a session runs in a repository whose local git configuration holds `oshbx.with`
- **THEN** the local git configuration is as it was before the session
