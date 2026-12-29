# Spec Delta

## MODIFIED Requirements

### Requirement: Every directory is on

Every directory of `agents/` and `plugins/` SHALL be on, in name order.
`oshbx plugins enable` SHALL turn a bundled one on by linking it there,
and `oshbx plugins disable` SHALL turn one off by removing that link.

#### Scenario: Turned off by removal

- **WHEN** a user removes a directory from `plugins/`
- **THEN** the next run doesn't load that plugin

#### Scenario: Name order

- **WHEN** the plugins `b` and `a` are on
- **THEN** the hooks of `a` run before those of `b`

### Requirement: oshbx never writes there

oshbx SHALL NOT create, change or remove anything in the configuration folder.
The exceptions are the link `oshbx plugins enable` makes, the folder it makes for that link,
and the link `oshbx plugins disable` removes.
Everything else in the folder, and how it got there, is the user's business.

#### Scenario: A setup and a session

- **WHEN** `oshbx setup` and then a session complete
- **THEN** the configuration folder contains the same files as before, unchanged

#### Scenario: Enable and disable

- **WHEN** `oshbx plugins enable docker` and then `oshbx plugins disable docker` run
- **THEN** the configuration folder contains what it contained before,
  apart from the folder `plugins/` that the first command made

### Requirement: Without an agent

When two agents or more are on and `agent=` gives none, a session or a `rebuild` SHALL stop.
It SHALL list the agents that are on, each with its `oshbx <name>` form.
With none on, oshbx SHALL say to run `oshbx plugins enable <agent>`.

#### Scenario: Agents without a setting

- **WHEN** `oshbx` runs, the agents `claude` and `opencode` are on, and `config` names neither
- **THEN** oshbx stops and prints `oshbx claude` and `oshbx opencode`

#### Scenario: None on

- **WHEN** `oshbx` runs and no agent is on
- **THEN** oshbx stops with one line that says to run `oshbx plugins enable <agent>`

## ADDED Requirements

### Requirement: Bundled agents and plugins are off until enabled

The agents and plugins that come with oshbx, in `agents/` and `plugins/` beside its entry point,
SHALL be off until they're in the configuration folder.
They SHALL be the ones `oshbx plugins enable` turns on.

#### Scenario: Nothing in the folder

- **WHEN** the configuration folder lacks an agent and a plugin, and `oshbx plugins` runs
- **THEN** every bundled agent and plugin says `off`, and none says `on`

#### Scenario: Enabled

- **WHEN** `oshbx plugins enable docker` runs
- **THEN** `plugins/docker` of the configuration folder is a link to the bundled `plugins/docker`,
  and the next run loads the plugin

### Requirement: The enable command

`oshbx plugins enable NAME...` SHALL take one name or more, each matching `^[a-z][a-z0-9-]*$`.
It SHALL check every name before it links any,
and link each bundled one into `agents/` or `plugins/` of the configuration folder.

#### Scenario: Several names

- **WHEN** `oshbx plugins enable opencode docker pass` runs
- **THEN** the three are on afterwards, each as a link to the bundled one

#### Scenario: A name that is not allowed

- **WHEN** `oshbx plugins enable My_Tool` runs
- **THEN** oshbx exits with status 1 and states the rule of a name

### Requirement: The names enable refuses

`oshbx plugins enable` SHALL report a name that is on already and leave it as it is.
Any other name it refuses SHALL stop the command with status 1 before anything is linked.
The command prints one line that says what is wrong and how to fix it.

#### Scenario: On already

- **WHEN** `oshbx plugins enable docker` runs twice
- **THEN** the second run says that `docker` is on already and exits with status 0.
  The folder is as it was

#### Scenario: No such name

- **WHEN** `oshbx plugins enable docker nothere` runs
- **THEN** oshbx exits with status 1 with one line that gives `nothere` and says
  that `oshbx plugins` lists the bundled ones, and `plugins/docker` isn't there

#### Scenario: A link whose target is gone

- **WHEN** `plugins/mise` is a link to a path that doesn't exist, and `oshbx plugins enable mise` runs
- **THEN** oshbx exits with status 1 with one line that says to run `oshbx plugins disable mise` first

#### Scenario: A file in the way

- **WHEN** `plugins/docker` is a file, and `oshbx plugins enable docker` runs
- **THEN** oshbx exits with status 1 with one line that gives the file and says how to remove it,
  and the file is still there

### Requirement: The disable command

`oshbx plugins disable NAME...` SHALL take one name or more, each matching `^[a-z][a-z0-9-]*$`.
It SHALL check every name before it removes any.
It SHALL remove a link of `agents/` or `plugins/` of the configuration folder, whatever its target.
It SHALL NOT remove anything else.

#### Scenario: A link

- **WHEN** `plugins/docker` is a link and `oshbx plugins disable docker` runs
- **THEN** the link is gone, and `docker` is off at the next run

#### Scenario: A link whose target is gone

- **WHEN** `plugins/mise` is a link to a path that doesn't exist, and `oshbx plugins disable mise` runs
- **THEN** the link is gone

### Requirement: The names disable refuses

`oshbx plugins disable` SHALL report a name that has no entry in the configuration folder as off already, with status 0.
A directory there SHALL stop the command with status 1, which names it and says how to remove it.

#### Scenario: Off already

- **WHEN** `oshbx plugins disable podman` runs and no entry of the configuration folder is called `podman`
- **THEN** oshbx says that `podman` is off already and exits with status 0.
  The folder is as it was

#### Scenario: A directory of the user's

- **WHEN** `plugins/mine` is a directory and not a link, and `oshbx plugins disable docker mine` runs
- **THEN** oshbx exits with status 1 with a message that names `plugins/mine` and says how to remove it,
  and `plugins/docker` and `plugins/mine` are both still there

### Requirement: The overview

`oshbx plugins` SHALL print one line per bundled agent and plugin,
and per directory or link of `agents/` and `plugins/` of the configuration folder.
It SHALL exit with status 0.
A line SHALL give the kind, `on` or `off`, the name, and where it comes from.
That is `bundled`, or its path in the configuration folder when it's on from there and isn't a link to the bundled one.

#### Scenario: On and off

- **WHEN** `docker` is enabled, `plugins/mine` is a directory of the configuration folder, and `oshbx plugins` runs
- **THEN** the lines of `docker` and `mine` say `on`, the one of `mine` gives its path in the configuration folder,
  and every other bundled one says `off` and `bundled`

#### Scenario: The order

- **WHEN** `oshbx plugins` runs
- **THEN** the agents come first, each kind is in name order, and a name has one line

### Requirement: plugins runs before the plugins load

`oshbx plugins`, and its `enable` and `disable`, SHALL run while the configuration folder lacks agents and plugins.
It SHALL run without reading `config` or sourcing `plugin.sh`.

#### Scenario: A plugin that fails to load

- **WHEN** `plugin.sh` of a plugin that is on fails to load, and `oshbx plugins disable` runs with its name
- **THEN** the link of that plugin is gone

#### Scenario: A setting that stops oshbx

- **WHEN** `config` holds a setting oshbx doesn't know, and `oshbx plugins` runs
- **THEN** it prints the overview
