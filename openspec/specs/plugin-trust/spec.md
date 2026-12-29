# plugin-trust Specification

## Purpose

The wants of a plugin, shown before a plugin of the configuration folder runs and again when it changes,
and printed whenever the user asks.
A bundled plugin is trusted with oshbx.

## Requirements

### Requirement: The wants of a plugin

The wants of a plugin SHALL be the lines that say what it asks for:
each line of its conf and of the `*.conf` drop-ins of its drop-in directory, and, for a file that gives it something,
one line: `profile <id>`, `network rules of PATH`, `layer <file>`, `sandbox <function>`,
`host command NAME` after a `driver` line, `file <name>` for a file of another kind that oshbx reads,
and `host code` when it has a `plugin.sh`.
An `image/`, a `profile.yaml` and a `*.plugin.sh` of its drop-in directory SHALL count the same,
and each of their lines SHALL give the drop-in.
A profile that allows every MCP method SHALL add `mcp: every tool`.

#### Scenario: A harness

- **WHEN** someone reads the wants of `claude`
- **THEN** they name the host directory it copies and the directory it keeps, and no line says `host code`

#### Scenario: A driver

- **WHEN** someone reads the wants of `docker`
- **THEN** a line says `host command docker` and another `host code`

#### Scenario: The gateway

- **WHEN** someone reads the wants of `docker-mcp`
- **THEN** a line says `profile mcp-gateway` and the next `mcp: every tool`

#### Scenario: A drop-in

- **WHEN** the drop-in directory of `docker-mcp` holds `10-strict.conf` with a `diagnose` line and `20-tools.yaml`
- **THEN** the wants give the two drop-ins,
  print that line and say `network rules of /home/me/.config/oshbx/plugins/docker-mcp.d/20-tools.yaml`

#### Scenario: A layer, hooks and a profile of a drop-in

- **WHEN** the drop-in directory of `docker-mcp` holds `image/Dockerfile`, `30-token.plugin.sh` and `profile.yaml`
- **THEN** the wants say `layer image/Dockerfile`, `host code` and `profile` with the id of that file,
  each naming the drop-in, and not the `profile.yaml` of the plugin

### Requirement: How the wants begin

The wants SHALL start with the name of the plugin and with its description when it has a conf.
`network rules of PATH` SHALL cover the `network.yaml` of the plugin and each `*.yaml` drop-in,
each with the path of the file, and `sandbox <function>` its `sandbox.sh` and each `*.sh` drop-in.

#### Scenario: A plugin without a conf

- **WHEN** someone reads the wants of `anthropic`
- **THEN** they start with `anthropic` and give its profile, and no line says `host code`

### Requirement: The wants on demand

`oshbx plugins wants NAME...` SHALL print the wants of any plugin, on or off, bundled or not, and ask nothing.
It SHALL exit with status 0, but with status 1 for a name that is no plugin or for a plugin oshbx refuses, saying why.
For a copy of a bundled plugin it SHALL list, after the wants, the files that differ from the bundled ones.

#### Scenario: Shown on demand

- **WHEN** `oshbx plugins wants mise docker-mcp` runs
- **THEN** oshbx prints the wants of `mise` and then those of `docker-mcp`, and exits with status 0

#### Scenario: An unknown name

- **WHEN** `oshbx plugins wants nosuch` runs
- **THEN** oshbx says that `nosuch` is no plugin and exits with status 1

#### Scenario: A copy of a bundled plugin

- **WHEN** the `plugins/` of the configuration folder holds `mise` and `oshbx plugins wants mise` runs
- **THEN** after the wants comes the list of the files that differ from the bundled `mise`

### Requirement: Enable asks

When `oshbx plugins enable NAME...` turns on a plugin of the configuration folder,
oshbx SHALL print its wants and ask `Turn NAME on? [y/N]` before it writes `config`.
A bundled plugin SHALL be turned on without a question.
When the drop-in directory of a bundled plugin has a drop-in,
oshbx SHALL print the wants of the drop-ins and ask `Trust the drop-ins of NAME? [y/N]`.
On yes it SHALL write their record.
Every refusal of a plugin SHALL come before the question.
With `--yes` it SHALL not ask.
A plugin of the configuration folder that has the name of a bundled one SHALL be shown as replacing it,
with the files that differ.

#### Scenario: A plugin turned on

- **WHEN** the user runs `oshbx plugins enable mine`, a plugin of the configuration folder, and answers no
- **THEN** the question was `Turn mine on? [y/N]`, oshbx printed what `mine` gets, and `config` doesn't name `mine`

#### Scenario: A bundled plugin

- **WHEN** the user runs `oshbx plugins enable mise`
- **THEN** `config` names `mise`, and oshbx asked nothing

#### Scenario: A bundled plugin with drop-ins

- **WHEN** the user runs `oshbx plugins enable docker-mcp`, a bundled plugin whose drop-in directory has two drop-ins,
  and answers yes
- **THEN** the question was `Trust the drop-ins of docker-mcp? [y/N]`, oshbx printed the lines of the two drop-ins,
  and the drop-ins are trusted

#### Scenario: A script

- **WHEN** `oshbx plugins enable --yes mine` runs where no one can answer
- **THEN** `config` names `mine`, and `mine` is trusted

#### Scenario: A plugin oshbx refuses

- **WHEN** `plugins/mine` has a conf with a key oshbx doesn't know and `oshbx plugins enable mine` runs
- **THEN** oshbx stops with the refusal, asks nothing, `config` doesn't name `mine`, `mine` is off,
  and oshbx doesn't write a record

#### Scenario: A copy of a bundled plugin

- **WHEN** the `plugins/` of the configuration folder holds `mise` and the user turns it on
- **THEN** the prompt says that it replaces the bundled `mise` and lists the files that differ

#### Scenario: A plugin with drop-ins

- **WHEN** the drop-in directory of `mine` contains two drop-ins and the user turns `mine` on
- **THEN** the prompt gives the two drop-ins and prints their lines

### Requirement: The answer

`y` or `yes` SHALL answer yes, and anything else no. With several names,
each SHALL be asked on its own and a refusal SHALL stop nothing else.

#### Scenario: Answered with yes

- **WHEN** the user answers `y` or `yes` to `oshbx plugins enable mine`
- **THEN** `config` names `mine`, and `mine` is trusted

#### Scenario: Several names

- **WHEN** `oshbx plugins enable one two` runs and the user answers no to `one` and yes to `two`
- **THEN** `config` names `two` and not `one`, and the exit status is 1

### Requirement: A plugin the user refuses

A plugin of the configuration folder that the user refuses to trust SHALL stay as it was, off or on,
and `oshbx plugins enable` SHALL then exit with status 1, with `config` naming the plugins the user agreed to.
For one that stays on it SHALL say `oshbx plugins disable NAME`:
the next command stops on it as "A command stops on a plugin that isn't trusted" says.
The drop-ins of a bundled plugin that the user refuses SHALL be treated the same: no record is written,
and for a plugin that stays on it SHALL say `oshbx plugins disable NAME`.
Where no one can answer, the answer is no and oshbx names `oshbx plugins enable --yes NAME`.

#### Scenario: Refused while off

- **WHEN** `mine` is off and the user answers no to `oshbx plugins enable mine`
- **THEN** `mine` is off, the exit status is 1, and oshbx says `mine stays off`

#### Scenario: Refused while on

- **WHEN** `mine` is on and changed, and the user answers no to `oshbx plugins enable mine`
- **THEN** `mine` stays on, its record is as it was, oshbx says `oshbx plugins disable mine`,
  and the next command stops on it

#### Scenario: The drop-ins of a bundled plugin refused

- **WHEN** `docker-mcp` is on with a drop-in that was never trusted, and the user answers no
- **THEN** no record is written, oshbx says `oshbx plugins disable docker-mcp`, and the next command stops

#### Scenario: No answer

- **WHEN** `oshbx plugins enable mine` runs where no one can answer, without `--yes`
- **THEN** the answer is no, and oshbx says `oshbx plugins enable --yes mine`

### Requirement: The trust is recorded

oshbx SHALL record, under `<state>/trust/NAME` and for each plugin of the configuration folder it trusts,
the wants it showed and a hash of every file of it that oshbx reads.
Those are the conf with its drop-ins, the code, the profile, its network rules and the files of its image layer.
A file oshbx doesn't read, as a `README.md`, doesn't count.
For a bundled plugin whose drop-in directory holds a drop-in, oshbx SHALL record, under `<state>/trust/NAME.d`,
the wants of the drop-ins and a hash of every drop-in and of every file of an `image/` among them.
A bundled plugin without drop-ins SHALL have no record.
`oshbx plugins disable NAME` SHALL remove the record of NAME and of its drop-ins.

#### Scenario: A file changed

- **WHEN** a byte of a file of a trusted plugin changes
- **THEN** the hash oshbx computes differs from the one it recorded

#### Scenario: A drop-in changed

- **WHEN** a drop-in of a trusted plugin changes
- **THEN** the hash oshbx computes differs from the one it recorded

#### Scenario: A file oshbx doesn't read

- **WHEN** the `README.md` of a trusted plugin changes
- **THEN** the hash oshbx computes is the one it recorded, and oshbx doesn't stop

#### Scenario: The drop-ins of a bundled plugin

- **WHEN** `docker-mcp`, a bundled plugin, is on with two drop-ins and the user agrees to trust them
- **THEN** `<state>/trust/docker-mcp.d` holds the wants of the two drop-ins and their hashes,
  and no record of `docker-mcp` is there

#### Scenario: Turned off

- **WHEN** `oshbx plugins disable mine` runs
- **THEN** no record of `mine` is left

### Requirement: The record comes first

oshbx SHALL write the record of a plugin before it writes `config`.
A state folder it can't write to SHALL stop `oshbx plugins enable` before `config` changes, naming the cause.

#### Scenario: A state folder that can't be written

- **WHEN** the state folder can't be written and the user agrees to turn `mine` on
- **THEN** `oshbx plugins enable` stops naming the cause, and `config` doesn't name `mine`

### Requirement: A command stops on a plugin that isn't trusted

Every command but `ls`, `halt`, `plugins`, `help`, `-v` and `completion` SHALL stop,
before anything of the plugins runs,
when a plugin of the configuration folder that is on has no record or a different hash,
or when the drop-in directory of a bundled plugin that is on has a drop-in and has no record or a different hash.
It SHALL give every such plugin, print the want lines added or removed since the record,
and give the files that changed. and say to run `oshbx plugins enable` once with every name,
or `oshbx plugins disable NAME` to turn one off.
It SHALL NOT ask there.

#### Scenario: Never trusted

- **WHEN** `oshbx` runs and `config` names `mine`, a plugin of the configuration folder that was never trusted
- **THEN** oshbx stops with one line that names `mine` and says `oshbx plugins enable mine`

#### Scenario: The drop-ins of a bundled plugin

- **WHEN** `oshbx` runs and the drop-in directory of `docker-mcp`, on and bundled,
  holds a drop-in that was never trusted
- **THEN** oshbx stops with one line that gives the drop-ins of `docker-mcp` and says `oshbx plugins enable docker-mcp`

#### Scenario: A drop-in of a bundled plugin changed

- **WHEN** a drop-in of `docker-mcp` changed since it was trusted
- **THEN** oshbx stops, names the file, and says to run `oshbx plugins enable docker-mcp`

#### Scenario: Its code changed

- **WHEN** the `plugin.sh` of a trusted plugin of the configuration folder that is on changed since it was trusted
- **THEN** oshbx stops, names the file, and says to run `oshbx plugins enable NAME`

#### Scenario: It wants more

- **WHEN** the conf of a trusted plugin gained a `copy` line
- **THEN** oshbx stops and prints that line

#### Scenario: Several at once

- **WHEN** the plugins `one` and `two`, of the configuration folder, are on and neither is trusted
- **THEN** the stop gives both and one command, `oshbx plugins enable one two`

#### Scenario: A bundled plugin updated

- **WHEN** oshbx was updated and the files of a bundled plugin that is on changed
- **THEN** no command stops for it

### Requirement: A plugin that is on and changed

`oshbx plugins enable NAME` of a plugin of the configuration folder that is on SHALL ask again
when its hash differs from the record, and write the record again when the user agrees.
The same SHALL hold for the drop-ins of a bundled plugin that is on.
When nothing changed, or for a bundled plugin without drop-ins, it SHALL say the plugin is on already.

#### Scenario: Changed while on

- **WHEN** the conf of `mine` gained a line while it is on, and `oshbx plugins enable mine` runs
- **THEN** oshbx prints the line that was added and asks

#### Scenario: The drop-ins changed while on

- **WHEN** a drop-in of `docker-mcp` gained a line while it is on and trusted,
  and `oshbx plugins enable docker-mcp` runs
- **THEN** oshbx prints the line that was added and asks

#### Scenario: Trusted already

- **WHEN** `oshbx plugins enable mine` runs and nothing of `mine` changed since it was trusted
- **THEN** oshbx says that `mine` is on already and exits with status 0
