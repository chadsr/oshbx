# configuration Specification

## Purpose

The one folder oshbx reads to know what's on.
This document covers what oshbx checks there and how it chooses the harness of a run,
and how every location oshbx uses resolves through the XDG variables.
It covers too how a bundled plugin is turned on and off.

## Requirements

### Requirement: One configuration folder

oshbx SHALL read its configuration from `${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/` and from nowhere else:
an optional `config` file, and the directories `plugins/` and `bases/`.
A directory of `plugins/` is one plugin, of a group or of none, and oshbx loads it when `config` names it,
in place of a bundled plugin of the same name.
`oshbx.with` is the one exception, a setting of one repository:
oshbx SHALL read it from the local git configuration of that repository alone.

#### Scenario: What's on

- **WHEN** `config` holds `plugins=opencode mise`
- **THEN** the `opencode` harness and the `mise` plugin are on.
  The others are off

### Requirement: The plugins that are on

The plugins that are on SHALL be the names in the `plugins=` line of `config`, with blanks between the names,
and oshbx SHALL load them in name order.
A directory of `plugins/` alone SHALL turn nothing on.
A plugin SHALL be on only through a `plugins=` line.

#### Scenario: Name order

- **WHEN** `config` holds `plugins=b a`
- **THEN** the hooks of `a` run before those of `b`

#### Scenario: No line

- **WHEN** `config` has no `plugins=` line
- **THEN** no plugin is on, and `oshbx plugins` says `off` for each

#### Scenario: A directory alone

- **WHEN** `plugins/mine` is a directory of the configuration folder and `config` doesn't name `mine`
- **THEN** `mine` is off at the next run

### Requirement: The configuration state is in `config`

What's on and the default of each group SHALL be said by `config` alone,
and by no other file of the configuration folder.
A copy of the configuration folder on another machine that has oshbx SHALL give the same plugins on
and the same defaults.

#### Scenario: Another machine

- **WHEN** the configuration folder is copied to a machine that has oshbx installed in another place
- **THEN** the same plugins are on, with the same defaults, with no step by hand

### Requirement: oshbx never writes there

oshbx SHALL NOT create, change or remove anything in the configuration folder, apart from `config`:
the lines that `oshbx plugins enable`, `oshbx plugins disable` and `oshbx plugins GROUP default NAME` write in it.
Everything else in the folder, and how it got there, is the user's business.

#### Scenario: A setup and a session

- **WHEN** `oshbx setup` and then a session complete
- **THEN** the configuration folder contains the same files as before, unchanged

#### Scenario: Enable and disable

- **WHEN** `oshbx plugins enable docker` and then `oshbx plugins disable docker` run
- **THEN** `config` has an empty `plugins=` line, and the rest of the folder is as it was

#### Scenario: A default set

- **WHEN** `oshbx plugins harness default opencode` runs
- **THEN** `config` holds one `harness=` line, `harness=opencode`, and the rest of the folder is as it was

#### Scenario: A plugin of the user's turned off

- **WHEN** `oshbx plugins disable mine` runs and `plugins/mine` is a directory
- **THEN** `config` doesn't name `mine`, and `plugins/mine` is as it was

### Requirement: Checks on names and files

A name in the `plugins=` line SHALL match `^[a-z][a-z0-9-]*$`,
and the directory it names SHALL contain at least one of `plugin.sh`, `image/`, `network.yaml`,
`sandbox.sh` or `profile.yaml`. oshbx SHALL stop, before anything runs, and say what fails.

#### Scenario: A name that is not allowed

- **WHEN** `config` holds `plugins=My_Tool`
- **THEN** oshbx stops, names `My_Tool`, and states the rule

#### Scenario: No plugin file

- **WHEN** the directory of a plugin that's on contains none of the five files
- **THEN** oshbx stops and names the directory

### Requirement: A plugin on without a directory

A name in the `plugins=` line that is neither a directory of `plugins/` nor a bundled plugin SHALL stop oshbx,
which names it and says to run `oshbx plugins disable NAME`.
An entry of `plugins/` that is a link to a path that no longer exists SHALL stop oshbx with where the link points.
It SHALL stop it whether or not a bundled plugin has the name.

#### Scenario: A dangling link

- **WHEN** `plugins/mise` is a link to a path that doesn't exist and `config` names `mise`
- **THEN** oshbx stops, names `plugins/mise` and says where it points

#### Scenario: A name with no plugin

- **WHEN** `config` holds `plugins=nothere`
- **THEN** oshbx stops, names `nothere` and says to run `oshbx plugins disable nothere`

#### Scenario: A file in the way

- **WHEN** `plugins/docker` is a file and `config` names `docker`
- **THEN** oshbx stops and names the file

### Requirement: An unknown setting stops oshbx

oshbx SHALL stop, and give the setting and the file, on a line of `config` whose key it doesn't know.

#### Scenario: A misspelt setting

- **WHEN** `config` holds `aget=claude`
- **THEN** oshbx stops and names `aget` in `config`

### Requirement: The lines of config

oshbx SHALL accept blanks and a comment after a value in `config`.
With no `config` file, oshbx SHALL run with the defaults.

#### Scenario: Blanks after the value

- **WHEN** `config` holds `base=alpine` followed by blanks, and a session starts
- **THEN** the session starts with the base `alpine`

#### Scenario: No file

- **WHEN** the configuration folder has no `config` file
- **THEN** no plugin is on, and no group has a default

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

### Requirement: Bundled plugins are off until enabled

The plugins that come with oshbx, in `plugins/` beside its entry point, SHALL be off until `config` names them.
They SHALL be the ones `oshbx plugins enable` turns on.

#### Scenario: Nothing in the folder

- **WHEN** `config` has no `plugins=` line, and `oshbx plugins` runs
- **THEN** every bundled plugin says `off`, and none says `on`

#### Scenario: Enabled

- **WHEN** `oshbx plugins enable docker` runs
- **THEN** `config` holds `plugins=docker`, and the next run loads the bundled plugin

### Requirement: The enable command

`oshbx plugins enable NAME...` SHALL take one name or more, each matching `^[a-z][a-z0-9-]*$`.
It SHALL check every name before it writes, and add each to the names in the `plugins=` line of `config`.
A name SHALL be a bundled plugin or a directory of `plugins/` of the configuration folder.

#### Scenario: Several names

- **WHEN** `oshbx plugins enable opencode docker pass` runs
- **THEN** `config` holds `plugins=docker opencode pass`, and the three are on

#### Scenario: A plugin of the user's

- **WHEN** `plugins/mine` is a directory of the configuration folder and `oshbx plugins enable mine` runs
- **THEN** `config` names `mine`, and the next run loads it

#### Scenario: A name that is not allowed

- **WHEN** `oshbx plugins enable My_Tool` runs
- **THEN** oshbx exits with status 1 and states the rule of a name

### Requirement: The names enable refuses

`oshbx plugins enable` SHALL report a name that is on already and leave the line as it is.
Any other name it refuses SHALL stop the command with status 1 before anything is written,
with one line that says what is wrong and how to fix it.

#### Scenario: On already

- **WHEN** `oshbx plugins enable docker` runs twice
- **THEN** the second run says that `docker` is on already and exits with status 0.
  The line is as it was

#### Scenario: No such name

- **WHEN** `oshbx plugins enable docker nothere` runs
- **THEN** oshbx exits with status 1 with one line that gives `nothere` and says
  that `oshbx plugins` lists the bundled ones, and `config` doesn't name `docker`

#### Scenario: A link whose target is gone

- **WHEN** `plugins/mise` is a link to a path that doesn't exist, `config` doesn't name `mise`,
  and `oshbx plugins enable mise` runs
- **THEN** oshbx exits with status 1 with one line that says oshbx leaves the link and how to remove it,
  and the link is still there

#### Scenario: A file in the way

- **WHEN** `plugins/docker` is a file, and `oshbx plugins enable docker` runs
- **THEN** oshbx exits with status 1 with one line that gives the file and says how to remove it,
  and the file is still there

### Requirement: The disable command

`oshbx plugins disable NAME...` SHALL take one name or more, each matching `^[a-z][a-z0-9-]*$`.
It SHALL check every name before it writes, and drop each from the names in the `plugins=` line of `config`.
It SHALL leave every directory of `plugins/` where it is.
It SHALL delete nothing in OpenShell:
when the plugin it turns off brings a profile and OpenShell still holds the provider of that profile,
it SHALL print one line with the command that deletes it.

#### Scenario: A bundled plugin

- **WHEN** `config` names `docker` and `oshbx plugins disable docker` runs
- **THEN** `config` doesn't name `docker`, and `docker` is off at the next run

#### Scenario: A link

- **WHEN** `plugins/mine` is a link to a directory elsewhere and `oshbx plugins disable mine` runs
- **THEN** `config` doesn't name `mine`, `mine` is off at the next run, and the link is still there

#### Scenario: A link whose target is gone

- **WHEN** `plugins/mise` is a link to a path that doesn't exist and `oshbx plugins disable mise` runs
- **THEN** `config` doesn't name `mise`, and the link is still there

#### Scenario: A plugin of the user's

- **WHEN** `config` names `mine`, `plugins/mine` is a directory, and `oshbx plugins disable mine` runs
- **THEN** `config` doesn't name `mine`, and `plugins/mine` is as it was

#### Scenario: The provider stays

- **WHEN** `oshbx plugins disable anthropic` runs and OpenShell still holds the provider `anthropic`
- **THEN** `config` doesn't name `anthropic`, the provider is still there,
  and oshbx prints one line that gives `openshell provider delete anthropic`

### Requirement: The names disable refuses

`oshbx plugins disable` SHALL report a name that `config` doesn't name as off already, with status 0.
A name that is not allowed SHALL stop the command with status 1 before anything is written,
and the line SHALL be as it was.

#### Scenario: Off already

- **WHEN** `oshbx plugins disable podman` runs and `config` doesn't name `podman`
- **THEN** oshbx says that `podman` is off already and exits with status 0.
  The line is as it was

#### Scenario: A directory of the user's

- **WHEN** `plugins/mine` is a directory and not a link, and `oshbx plugins disable docker mine` runs
- **THEN** `config` names neither `docker` nor `mine`, and `plugins/mine` is as it was

#### Scenario: A name that is not allowed

- **WHEN** `oshbx plugins disable docker My_Tool` runs and `config` names `docker`
- **THEN** oshbx exits with status 1 and states the rule of a name, and `config` still names `docker`

### Requirement: The overview

`oshbx plugins` SHALL print one line per bundled plugin,
per directory or link of `plugins/` of the configuration folder, and per name in the `plugins=` line,
and exit with status 0.
A line SHALL give the group (`harness`, `credential` or `-`), `on` when `config` names the plugin and `off` otherwise,
the default, the name, and where it comes from: `bundled` when oshbx loads the bundled directory,
and the path of the entry of the configuration folder otherwise.

#### Scenario: On and off

- **WHEN** `config` holds `plugins=docker mine` and `plugins/mine` is a directory of the configuration folder
- **THEN** the lines of `docker` and `mine` say `on`, the one of `docker` says `bundled`,
  the one of `mine` gives its path in the configuration folder, and every other bundled one says `off` and `bundled`

#### Scenario: The order

- **WHEN** `oshbx plugins` runs
- **THEN** the harnesses come first, then the credential plugins, each in name order,
  then the plugins of no group in name order, and a name has one line

#### Scenario: A harness the user wrote

- **WHEN** `plugins/codex` is a directory the user wrote, its `plugin.sh` calls `oshbx_harness`,
  and `config` names `codex`
- **THEN** the line of `codex` says `on` and `harness`, and gives its path in the configuration folder

#### Scenario: One that replaces a bundled plugin

- **WHEN** `plugins/mise` is a directory of the configuration folder and `config` names `mise`
- **THEN** `mise` has one line, which says `on` and gives the path of that directory

### Requirement: plugins runs before the plugins load

`oshbx plugins`, and its `enable`, `disable` and `<group> default` words, SHALL run while nothing is sourced:
they SHALL run without sourcing any `plugin.sh`, and tell a plugin's group from a line of its file.
They SHALL read `harness=`, `credential=` and `plugins=` from `config` alone:
a setting oshbx doesn't know SHALL not stop them.

#### Scenario: A plugin that fails to load

- **WHEN** `plugin.sh` of a plugin that is on fails to load, and `oshbx plugins disable` runs with its name
- **THEN** `config` doesn't list the plugin

#### Scenario: A setting that stops oshbx

- **WHEN** `config` holds a setting oshbx doesn't know, and `oshbx plugins` runs
- **THEN** it prints the overview

#### Scenario: A default set with a broken plugin

- **WHEN** `plugin.sh` of a harness that is on fails to load, and `oshbx plugins harness default opencode` runs
- **THEN** `config` holds `harness=opencode`

### Requirement: The default of a group

When oshbx needs the default of a group, it SHALL take the plugin that `config` names when it's of that group and on,
and else the one plugin of the group that is on, when there is one.
With two or more of the group on and none named, oshbx SHALL stop, name them,
and say to run `oshbx plugins GROUP default NAME`.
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

The overview SHALL say `set` for the plugin that `config` names as the default of its group,
`auto` for a plugin that is the only one of its group that is on when `config` names none,
and `-` for every other plugin.

#### Scenario: The default column

- **WHEN** `config` holds `harness=claude`, the harnesses `claude` and `opencode` are on,
  `pass` is the one credential plugin that is on, and `docker` is on
- **THEN** the line of `claude` says `set`, the one of `opencode` says `-`, the one of `pass` says `auto`,
  and the one of `docker` says `-`

### Requirement: The settings of config

`config` SHALL hold `key=value` lines, one setting per line.
The settings are `harness` (the default harness), `credential` (the default credential plugin), `plugins`
(the plugins that are on, their names separated by blanks),
`base` (the base image, falling back to bundled `bases/` when absent from the configuration folder), `from`
(prebuilt image or rootfs archive), and `template` (OpenShell template).

#### Scenario: A default harness

- **WHEN** `config` holds `harness=claude` and the `claude` harness is on
- **THEN** a session without a harness word runs the `claude` harness

#### Scenario: A comment after the value

- **WHEN** `config` holds `harness=claude # the harness to run`
- **THEN** a session without a harness word runs the `claude` harness

#### Scenario: A default credential plugin

- **WHEN** `config` holds `credential=pass`, and the credential plugins `pass` and `keychain-macos` are on
- **THEN** `oshbx setup` asks the `pass` plugin alone for a credential

#### Scenario: The plugins that are on

- **WHEN** `config` holds `plugins=claude docker`
- **THEN** the `claude` harness and the `docker` plugin are on

#### Scenario: A comment after the names

- **WHEN** `config` holds `plugins=claude docker # for work`
- **THEN** the `claude` harness and the `docker` plugin are on

### Requirement: `from=` or `template=`, not both

`config` SHALL NOT hold a value for both `from` and `template`.

#### Scenario: Both

- **WHEN** `config` holds a value for `from` and a value for `template`
- **THEN** oshbx stops, names `config` and says that the two can't be set together

### Requirement: Commands without a harness

`pull`, `push`, `stop`, `discard`, `prune`, `setup`, `ls` and `halt` SHALL run without a harness on.
A session and a `rebuild` SHALL stop when no harness can be chosen.

#### Scenario: A stop with no harness

- **WHEN** `oshbx stop` runs and no harness is on
- **THEN** the stop runs
