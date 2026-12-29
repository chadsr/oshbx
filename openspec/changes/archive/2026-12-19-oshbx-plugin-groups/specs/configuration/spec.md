# Spec Delta

## ADDED Requirements

### Requirement: The default of a group

When oshbx needs the default of a group, it SHALL take the plugin that `config` names when it's of that group and on.
Else it SHALL take the one plugin of the group that is on, when there is one.
With two or more of the group on and none named, oshbx SHALL stop.
It SHALL name them and say to run `oshbx plugins GROUP default NAME`.
With none on, oshbx SHALL stop and say to run `oshbx plugins enable NAME`.

#### Scenario: Named and on

- **WHEN** `harness=opencode` and two harnesses are on
- **THEN** `oshbx` runs the `opencode` harness

#### Scenario: One of the group on

- **WHEN** `config` has no `harness=` line and `plugins/opencode` alone is on
- **THEN** `oshbx` runs the `opencode` harness

#### Scenario: Two of the group and no default

- **WHEN** `oshbx` runs, the harnesses `claude` and `opencode` are on, and `config` names neither
- **THEN** oshbx stops, names `claude` and `opencode`, and says to run `oshbx plugins harness default NAME`

#### Scenario: None on

- **WHEN** `oshbx` runs and no harness is on
- **THEN** oshbx stops with one line that says to run `oshbx plugins enable <harness>`

### Requirement: A default that is off, or of another group

A `GROUP=` value that isn't a plugin of the group that is on SHALL stop oshbx, which says how to fix it.

#### Scenario: Named and not on

- **WHEN** `harness=claude` and the `claude` harness isn't on
- **THEN** oshbx stops, says that the `claude` harness isn't on, and says to run `oshbx plugins enable claude`

#### Scenario: Named and no harness

- **WHEN** `harness=docker`, the `docker` plugin is on and no harness is called `docker`
- **THEN** oshbx stops, says that `docker` is no harness, and names the harnesses that are on

### Requirement: A session lists the harnesses

When a session stops because no harness can be chosen,
oshbx SHALL list each harness that is on with its `oshbx <name>` form.

#### Scenario: Harnesses without a default

- **WHEN** `oshbx` runs, the harnesses `claude` and `opencode` are on, and `config` names neither
- **THEN** oshbx prints `oshbx claude`, `oshbx opencode` and `oshbx plugins harness default NAME`

### Requirement: A group's listing

`oshbx plugins harness` and `oshbx plugins credential` SHALL print the lines of the overview for the plugins of
that group alone, bundled and on, and exit with status 0.

#### Scenario: The harnesses

- **WHEN** `oshbx plugins harness` runs
- **THEN** it prints a line for `opencode` and one for `claude`, and none for `docker`

### Requirement: The default command

`oshbx plugins GROUP default NAME` SHALL take one name, of a plugin of that group that is on.
It SHALL replace the `GROUP=` line of `config` with `GROUP=NAME`, or add the line when `config` has none,
and print `==> the default GROUP is NAME`.
A plugin that is off SHALL stop the command with the line that turns it on.
A plugin of another group SHALL stop it, and the command SHALL name the plugins of the group that are on.

#### Scenario: Set

- **WHEN** `oshbx plugins harness default opencode` runs and `opencode` is on
- **THEN** it prints `==> the default harness is opencode`, and `config` holds `harness=opencode`

#### Scenario: Replaced

- **WHEN** `config` holds `harness=claude` and `oshbx plugins harness default opencode` runs
- **THEN** `config` holds one `harness=` line, `harness=opencode`

#### Scenario: Off

- **WHEN** `oshbx plugins harness default codex` runs and `codex` is off
- **THEN** oshbx stops and prints `codex is off: run 'oshbx plugins enable codex' first`

#### Scenario: Another group

- **WHEN** `oshbx plugins harness default docker` runs, `docker` is on, and the harnesses `claude` and `opencode` are on
- **THEN** oshbx stops and prints `docker is not a harness: the harnesses on are claude and opencode`

### Requirement: The default in the overview

The overview SHALL say `set` for the plugin that `config` names as the default of its group.
A plugin that is the only one of its group on gets `auto` when `config` names none.
All other plugins get `-`.

#### Scenario: The default column

- **WHEN** `config` holds `harness=claude`, the harnesses `claude` and `opencode` are on,
  `pass` is the one credential plugin that is on, and `docker` is on
- **THEN** the line of `claude` says `set`, the one of `opencode` says `-`, the one of `pass` says `auto`,
  and the one of `docker` says `-`

### Requirement: The settings of config

`config` SHALL hold `key=value` lines, one setting per line.
Blanks and a comment may follow a value.
The settings are `harness` (the default harness), `credential` (the default credential plugin) and `base`.
`base` is the base image, falling back to bundled `bases/` when absent from the configuration folder.
`from` is a prebuilt image or rootfs archive, and `template` is the OpenShell template.
`from` and `template` SHALL NOT both have a value.
No file means no setting.

#### Scenario: A default harness

- **WHEN** `config` holds `harness=claude` and the `claude` harness is on
- **THEN** a session without a harness word runs the `claude` harness

#### Scenario: A comment after the value

- **WHEN** `config` holds `harness=claude # the harness to run`
- **THEN** a session without a harness word runs the `claude` harness

#### Scenario: A default credential plugin

- **WHEN** `config` holds `credential=pass`, and the credential plugins `pass` and `keychain-macos` are on
- **THEN** `oshbx setup` asks the `pass` plugin alone for a credential

### Requirement: Commands without a harness

`pull`, `push`, `stop`, `discard`, `prune`, `setup`, `ls` and `halt` SHALL run without a harness on.
A session and a `rebuild` SHALL stop when no harness can be chosen.

#### Scenario: A stop with no harness

- **WHEN** `oshbx stop` runs and no harness is on
- **THEN** the stop runs

## MODIFIED Requirements

### Requirement: One configuration folder

oshbx SHALL read its configuration from `${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/` and from nowhere else.
It has an optional `config` file.
It also has the directories `plugins/` and `bases/`.
Each directory in `plugins/` is one plugin, of a group or of none.
`oshbx.with` is the one exception.
It is a setting of one repository. oshbx SHALL read it from the local git configuration of that repository alone.

#### Scenario: What's on

- **WHEN** the folder holds `plugins/opencode` and `plugins/mise`
- **THEN** the `opencode` harness and the `mise` plugin are on.
  The others are off

### Requirement: Every directory is on

Every directory of `plugins/` SHALL be on, in name order.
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
The exceptions are the link that `oshbx plugins enable` makes, and the folder it makes for that link.
Also excepted are the link that `oshbx plugins disable` removes.
The `GROUP=NAME` line that `oshbx plugins GROUP default NAME` writes in `config` is one too.
Everything else in the folder, and how it got there, is the user's business.

#### Scenario: A setup and a session

- **WHEN** `oshbx setup` and then a session complete
- **THEN** the configuration folder contains the same files as before, unchanged

#### Scenario: Enable and disable

- **WHEN** `oshbx plugins enable docker` and then `oshbx plugins disable docker` run
- **THEN** the configuration folder contains what it contained before,
  apart from the folder `plugins/` that the first command made

#### Scenario: A default set

- **WHEN** `oshbx plugins harness default opencode` runs
- **THEN** `config` holds one `harness=` line, `harness=opencode`, and the rest of the folder is as it was

### Requirement: Checks on names and files

A directory name SHALL match `^[a-z][a-z0-9-]*$`.
A directory of `plugins/` SHALL contain at least one of `plugin.sh`, `image/`, `network.yaml`,
`sandbox.sh` or `profile.yaml`. oshbx SHALL stop, before anything runs, and say what fails.

#### Scenario: A name that is not allowed

- **WHEN** `plugins/` holds a directory named `My_Tool`
- **THEN** oshbx stops, names the directory, and states the rule

#### Scenario: No plugin file

- **WHEN** a directory of `plugins/` contains none of the five files
- **THEN** oshbx stops and names the directory

### Requirement: A link without a target

A directory of `plugins/` that is a link to a path that no longer exists SHALL stop oshbx, which gives the link.

#### Scenario: A dangling link

- **WHEN** `plugins/mise` links to a path that doesn't exist
- **THEN** oshbx stops and names `plugins/mise`

### Requirement: Bundled plugins are off until enabled

The plugins that come with oshbx, in `plugins/` beside its entry point,
SHALL be off until they're in the configuration folder.
They SHALL be the ones `oshbx plugins enable` turns on.

#### Scenario: Nothing in the folder

- **WHEN** the configuration folder lacks a plugin, and `oshbx plugins` runs
- **THEN** every bundled plugin says `off`, and none says `on`

#### Scenario: Enabled

- **WHEN** `oshbx plugins enable docker` runs
- **THEN** `plugins/docker` of the configuration folder is a link to the bundled `plugins/docker`,
  and the next run loads the plugin

### Requirement: The enable command

`oshbx plugins enable NAME...` SHALL take one name or more, each matching `^[a-z][a-z0-9-]*$`.
It SHALL check every name before it links any, and link each bundled one into `plugins/` of the configuration folder.

#### Scenario: Several names

- **WHEN** `oshbx plugins enable opencode docker pass` runs
- **THEN** the three are on afterwards, each as a link to the bundled one

#### Scenario: A name that is not allowed

- **WHEN** `oshbx plugins enable My_Tool` runs
- **THEN** oshbx exits with status 1 and states the rule of a name

### Requirement: The disable command

`oshbx plugins disable NAME...` SHALL take one name or more, each matching `^[a-z][a-z0-9-]*$`.
It SHALL check every name before it removes any.
It SHALL remove a link of `plugins/` of the configuration folder, whatever its target.
It SHALL NOT remove anything else.
It SHALL delete nothing in OpenShell.
When the plugin it turns off brings a profile, and OpenShell still has the provider, it SHALL print one line.
That line has the command that deletes the provider.

#### Scenario: A link

- **WHEN** `plugins/docker` is a link and `oshbx plugins disable docker` runs
- **THEN** the link is gone, and `docker` is off at the next run

#### Scenario: A link whose target is gone

- **WHEN** `plugins/mise` is a link to a path that doesn't exist, and `oshbx plugins disable mise` runs
- **THEN** the link is gone

#### Scenario: The provider stays

- **WHEN** `oshbx plugins disable anthropic` runs and OpenShell still holds the provider `anthropic`
- **THEN** the link is gone, the provider is still there,
  and oshbx prints one line that gives `openshell provider delete anthropic`

### Requirement: The overview

`oshbx plugins` SHALL print one line per bundled plugin.
It SHALL also print one per directory or link of `plugins/` of the configuration folder, and exit with status 0.
A line SHALL give the group (`harness`, `credential` or `-`), `on` or `off`, the default and the name.
It SHALL also say where the plugin comes from.
That is `bundled`, or its path in the configuration folder when it's on from there and isn't a link to the bundled one.

#### Scenario: On and off

- **WHEN** `docker` is enabled, `plugins/mine` is a directory of the configuration folder, and `oshbx plugins` runs
- **THEN** the lines of `docker` and `mine` say `on`, the one of `mine` gives its path in the configuration folder,
  and every other bundled one says `off` and `bundled`

#### Scenario: The order

- **WHEN** `oshbx plugins` runs
- **THEN** the harnesses come first and then the credential plugins, each in name order.
  After those come the plugins of no group in name order.
  A name has one line.

#### Scenario: A harness the user wrote

- **WHEN** `plugins/codex` is a directory the user wrote and its `plugin.sh` calls `oshbx_harness`
- **THEN** the line of `codex` says `harness` and gives its path in the configuration folder

### Requirement: plugins runs before the plugins load

`oshbx plugins`, and its `enable`, `disable` and `<group> default` words, SHALL run while nothing is sourced.
They SHALL run without sourcing any `plugin.sh`, and tell a plugin's group from a line of its file.
They SHALL read `harness=` and `credential=` from `config` alone: a setting oshbx doesn't know SHALL not stop them.

#### Scenario: A plugin that fails to load

- **WHEN** `plugin.sh` of a plugin that is on fails to load, and `oshbx plugins disable` runs with its name
- **THEN** the link of that plugin is gone

#### Scenario: A setting that stops oshbx

- **WHEN** `config` holds a setting oshbx doesn't know, and `oshbx plugins` runs
- **THEN** it prints the overview

#### Scenario: A default set with a broken plugin

- **WHEN** `plugin.sh` of a harness that is on fails to load, and `oshbx plugins harness default opencode` runs
- **THEN** `config` holds `harness=opencode`

## RENAMED Requirements

- FROM: `### Requirement: Bundled agents and plugins are off until enabled`
- TO: `### Requirement: Bundled plugins are off until enabled`

## REMOVED Requirements

### Requirement: The agent named in config

**Reason**: One rule chooses the default of every group, `harness` and `credential`, and `configuration` states it once.
**Migration**: None.
`agent=` is no longer a setting.
`oshbx plugins harness default NAME` writes `harness=`.

### Requirement: The one agent on

**Reason**: The one rule of `configuration` covers it: the only plugin of a group that is on is its default.
**Migration**: None.

### Requirement: Without an agent

**Reason**: The one rule of `configuration` covers it, for every group.
**Migration**: None.

### Requirement: The config file

**Reason**: Its scenario sets a default agent, and the group `credential` has a setting too.
**Migration**: None.
The settings are `harness`, `credential`, `base`, `from` and `template`.

### Requirement: Commands without an agent

**Reason**: Its scenario says agent.
A session and a `rebuild` need a harness.
**Migration**: None.
