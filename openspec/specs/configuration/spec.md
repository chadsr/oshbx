# configuration Specification

## Purpose

The one folder oshbx reads to know what is on, what it checks there, how the agent of a run is chosen,
and how every location oshbx uses resolves through the XDG variables.

## Requirements

### Requirement: One configuration folder

oshbx SHALL read its configuration only from `${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/`: an optional `config` file,
and the directories `agents/`, `plugins/` and `bases/`.
Each directory in them is one agent, plugin or base.

#### Scenario: What is on

- **WHEN** the folder holds `agents/opencode` and `plugins/mise`
- **THEN** the `opencode` agent and the `mise` plugin are on, and nothing else is

### Requirement: Every directory is on

Every directory of `agents/` and `plugins/` SHALL be on,
in name order. oshbx SHALL have no command that turns one on or off.

#### Scenario: Turned off by removal

- **WHEN** a directory is removed from `plugins/`
- **THEN** the next run does not load that plugin

#### Scenario: Name order

- **WHEN** the plugins `b` and `a` are on
- **THEN** the hooks of `a` run before those of `b`

### Requirement: oshbx writes nothing there

oshbx SHALL NOT create, change or remove anything in the configuration folder.
What is in it, and how it got there, is the user's business.

#### Scenario: A setup and a session

- **WHEN** `oshbx setup` and then a session complete
- **THEN** the configuration folder holds exactly what it held before, unchanged

### Requirement: Names and files are checked

A directory name SHALL match `^[a-z][a-z0-9-]*$`.
A directory of `agents/` SHALL hold a `plugin.sh`, and a directory of `plugins/` SHALL hold at least one of `plugin.sh`,
`image/`, `network.yaml` or `sandbox.sh`. oshbx SHALL stop, before anything runs, and name what fails.

#### Scenario: A name that is not allowed

- **WHEN** `plugins/` holds a directory named `My_Tool`
- **THEN** oshbx stops, names the directory, and states the rule

#### Scenario: No plugin file

- **WHEN** an agent directory holds no `plugin.sh`
- **THEN** oshbx stops and names the directory

### Requirement: A link whose target is gone

A directory of `agents/` or `plugins/` that is a link to a path that no longer exists SHALL stop oshbx,
which names the link.

#### Scenario: A dangling link

- **WHEN** `plugins/mise` links to a path that does not exist
- **THEN** oshbx stops and names `plugins/mise`

### Requirement: The config file

`config` SHALL hold `key=value` lines, one setting per line; a value may be followed by blanks and a comment.
The settings are `agent` (the default agent), `base`
(the base image, falling back to bundled `bases/` when absent from the configuration folder),
`from` (prebuilt image or rootfs archive), and `template` (OpenShell template).
`from` and `template` SHALL NOT both be set.
No file means no setting.

#### Scenario: A default agent is set

- **WHEN** `config` holds `agent=claude` and the `claude` agent is on
- **THEN** a session without an agent word runs the `claude` agent

#### Scenario: A comment after the value

- **WHEN** `config` holds `agent=claude # the agent to run`
- **THEN** a session without an agent word runs the `claude` agent

### Requirement: An unknown setting stops oshbx

oshbx SHALL stop, and name the setting and the file, on a line of `config` whose key it does not know.

#### Scenario: A misspelt setting

- **WHEN** `config` holds `aget=claude`
- **THEN** oshbx stops and names `aget` in `config`

### Requirement: The agent named in config

The agent for a session without an agent word SHALL be the one `agent=` names.
When it names an agent that is not on, oshbx SHALL stop and say so.

#### Scenario: Named and on

- **WHEN** `agent=opencode` and two agents are on
- **THEN** `oshbx` runs the `opencode` agent

#### Scenario: Named and not on

- **WHEN** `agent=claude` and the `claude` agent is not on
- **THEN** oshbx stops and says that the `claude` agent is not on

### Requirement: The only agent

Without `agent=`, the agent for a session SHALL be the only agent that is on, when exactly one is.

#### Scenario: One agent on

- **WHEN** `config` names no agent and `agents/opencode` alone is on
- **THEN** `oshbx` runs the `opencode` agent

### Requirement: No agent can be chosen

When two agents or more are on and none is named, a session or a `rebuild` SHALL stop and list the agents that are on,
each with its `oshbx <name>` form.
With none on, oshbx SHALL name the agents folder.

#### Scenario: Two agents and no setting

- **WHEN** `oshbx` runs, the agents `claude` and `opencode` are on, and `config` names neither
- **THEN** oshbx stops and prints `oshbx claude` and `oshbx opencode`

#### Scenario: None on

- **WHEN** `oshbx` runs and no agent is on
- **THEN** oshbx stops and names the agents folder

### Requirement: Commands that need no agent

`pull`, `push`, `stop`, `discard`, `prune`, `setup`, `ls` and `halt` SHALL run with no agent on.

#### Scenario: A stop with no agent

- **WHEN** `oshbx stop` runs and no agent is on
- **THEN** the stop runs

### Requirement: Locations resolve through the XDG variables

Every XDG location SHALL resolve as `${XDG_<KIND>_HOME:-$HOME/<default>}`:
the oshbx folder and OpenShell's `profiles/` under the configuration home, and `oshbx-sync/` under the state home.
No host path that an XDG variable covers SHALL be written out.

#### Scenario: Variables set away from the defaults

- **WHEN** `XDG_CONFIG_HOME` and `XDG_STATE_HOME` point away from their defaults
- **THEN** oshbx reads its configuration and writes its state only there

#### Scenario: Variables unset

- **WHEN** `XDG_CONFIG_HOME` and `XDG_STATE_HOME` are unset
- **THEN** oshbx uses `$HOME/.config` and `$HOME/.local/state`

#### Scenario: The test suite checks it

- **WHEN** the test suite runs
- **THEN** it fails on `$HOME/.config`, `$HOME/.cache`,
  `$HOME/.local/share` or `$HOME/.local/state` written in the core, an agent or a plugin otherwise than in the fallback

### Requirement: Two fixed host paths

Two host paths have no XDG variable and SHALL stay fixed: the scratch folder, `${TMPDIR:-/tmp}/oshbx`,
because a failed pull can leave recovery copies there, and the skills folder, `$HOME/.agents/skills`,
a folder agents share by convention.

#### Scenario: A scratch folder elsewhere

- **WHEN** `TMPDIR` is set
- **THEN** oshbx keeps its scratch files under `$TMPDIR/oshbx`

### Requirement: Globals for plugins

oshbx SHALL define the configuration folder and the state folder once,
and plugins SHALL read them as globals and not spell out a home path: `OSHBX_CFG`, `STATE_DIR`,
and `OPENSHELL_CFG` for OpenShell's configuration root.

#### Scenario: A plugin finds the state folder

- **WHEN** a plugin reads `STATE_DIR` in a hook
- **THEN** it is the resolved `oshbx-sync` folder, wherever the XDG variables point
