# plugin-api Specification

## Purpose

How an agent or a plugin extends oshbx: the directory it lives in, what it may declare while oshbx loads it,
the hooks oshbx calls and when, and the helpers a hook may use.

## Requirements

### Requirement: Anatomy of an agent or plugin

An agent SHALL be a directory with a `plugin.sh`.
A plugin SHALL be a directory with at least one of `plugin.sh`, `sandbox.sh`, `image/` or `network.yaml`.
Either MAY hold a `sandbox.sh` with functions that run in the sandbox, an `image/` directory with an image layer,
a `network.yaml` with network rules, and a `README.md`.

#### Scenario: The minimum

- **WHEN** a plugin directory holds only `plugin.sh`, or only `image/` or `network.yaml`
- **THEN** it loads, and a layer is built only when `image/` is present

#### Scenario: Everything

- **WHEN** a directory holds `plugin.sh`, `sandbox.sh`, `image/` and `network.yaml`
- **THEN** oshbx builds its layer and adds its rules to the policy

### Requirement: The plugin file only declares

`plugin.sh` is bash that oshbx sources for every command but `ls` and `halt`.
It SHALL only declare: no output, and no check of the host.
Those belong in a hook.

#### Scenario: Two commands skip it

- **WHEN** `oshbx ls` or `oshbx halt` runs
- **THEN** no `plugin.sh` is sourced

#### Scenario: Every other command loads it

- **WHEN** any other command runs
- **THEN** the `plugin.sh` of every agent and plugin that is on is sourced before anything else is done

### Requirement: An agent registers its command

An agent's `plugin.sh` SHALL call `oshbx_agent CMD [ARG...]`, which registers the command a session of that agent runs.
An agent SHALL register one command, and a call with no command SHALL stop oshbx.

#### Scenario: A command with arguments

- **WHEN** an agent calls `oshbx_agent claude --sandbox`
- **THEN** `oshbx <that agent>` runs `claude --sandbox` in the sandbox

### Requirement: A plugin does not register a command

A plugin that is not an agent SHALL NOT call `oshbx_agent`.
A call from one SHALL stop oshbx, which names it.

#### Scenario: A plugin calls it

- **WHEN** the plugin `tools` calls `oshbx_agent`
- **THEN** oshbx stops and names `tools`

### Requirement: Names

Functions and globals of a plugin SHALL start with its name, and its hooks SHALL be named `<plugin>_<hook>`,
with each `-` of the name as `_`.

#### Scenario: A hook is found

- **WHEN** the plugin `my-tool` defines `my_tool_diagnose`
- **THEN** `oshbx diagnose` calls it

### Requirement: Declarations

While `plugin.sh` is sourced, an agent or plugin MAY call `oshbx_agent CMD [ARG...]`, `oshbx_driver [COMPUTE_DRIVER]`,
`oshbx_mount VOLUME DIR [ro]` and `oshbx_persist DIR SUFFIX`.
Only a plugin MAY call `oshbx_driver`, and at most one driver plugin SHALL be on.
A declaration that is incomplete, or that repeats one made before, SHALL stop oshbx and name the two.
A name with a blank or a quote, or a directory that is not absolute or has a blank, SHALL stop oshbx,
which names the value.

#### Scenario: A directory persisted twice

- **WHEN** two declarations persist the same directory
- **THEN** oshbx stops and names the two

#### Scenario: A mode that is not allowed

- **WHEN** `oshbx_mount` is called with a third argument other than `ro`
- **THEN** oshbx stops and prints the form `oshbx_mount VOLUME DIR [ro]`

#### Scenario: A name with a blank in it

- **WHEN** `oshbx_mount` or `oshbx_persist` is called with a name or a directory that holds a blank or a quote
- **THEN** oshbx stops and names the value

#### Scenario: A name of a compute driver that is not one

- **WHEN** `oshbx_driver` is called with a name that is not a lowercase letter, then lowercase letters, digits and `-`
- **THEN** oshbx stops and names the value

### Requirement: The suffix of a synced directory is oshbx's own

The suffix `checkout`, and every suffix that starts with `checkout.`,
SHALL be kept for the volumes of the directories oshbx syncs: a plugin SHALL NOT persist a directory under one.

#### Scenario: A suffix of oshbx

- **WHEN** a plugin persists a directory under the suffix `checkout` or one that starts with `checkout.`
- **THEN** oshbx stops and says the suffix is oshbx's own

### Requirement: Sandbox fragments

A `sandbox.sh` SHALL be POSIX sh that defines functions `oshbx_<command>` and nothing that runs while it is read.
It runs as the user of the sandbox, and is sent as text on every call.

#### Scenario: A plugin's sandbox command

- **WHEN** a hook calls `rsh tools /sandbox/repo`
- **THEN** `oshbx_tools` runs in the sandbox with `/sandbox/repo` as its argument

### Requirement: Hooks run in name order

The hooks of every agent and plugin that is on SHALL run as one list, in name order.
While one runs, `OSHBX_PLUGIN` and `OSHBX_PLUGIN_DIR` SHALL name the agent or plugin it belongs to.

#### Scenario: Its own plugin

- **WHEN** a hook of the plugin loaded second runs
- **THEN** `OSHBX_PLUGIN` names that plugin, not the last one loaded

### Requirement: A failing hook ends the command

A hook that fails SHALL end the command as inline code would.
What must not stop a session SHALL warn and return 0.

#### Scenario: A hook fails

- **WHEN** the `push_post` hook of a plugin returns 1
- **THEN** the command ends with an error and no later step runs

### Requirement: Captured hooks

The `secret` and `checkouts` hooks are captured: each SHALL return a status and never call `die`,
which would end the capture alone.
Each runs with `set -e` off, so it checks its own steps.

#### Scenario: A captured hook fails

- **WHEN** a `checkouts` hook returns 1
- **THEN** oshbx warns, leaves out its checkouts, and goes on

### Requirement: session_pre runs for the chosen agent alone

`session_pre` SHALL run in a session, before anything is built or pushed,
for the agent chosen for that session and for the plugins.
The hooks of the other agents SHALL not run.

#### Scenario: Two agents on

- **WHEN** a session of the agent `a` starts and the agent `b` is on
- **THEN** `a_session_pre` runs, `b_session_pre` does not, and the `session_pre` of every plugin runs

### Requirement: Removals before installs

In a push, `push_clean` SHALL run for every agent and plugin that is on right after the upload, then their `push_post`.
Neither runs for an extra checkout.
A plugin removes in `push_clean` what it installs in `push_post`.

#### Scenario: Two agents, one path

- **WHEN** the agent `a` removes a path in `push_clean` and the agent `b` copies its configuration to
  that path in `push_post`
- **THEN** the configuration of `b` is in the sandbox after the push

### Requirement: push_post is part of what was sent

`push_post` SHALL run after the upload and before the pushed tree is recorded.
What it writes under the checkout is part of what was sent in.

#### Scenario: A file added by a plugin

- **WHEN** a plugin writes a file under the checkout in `push_post`
- **THEN** that file is in the tree recorded as the base of the next pull

### Requirement: push_all_post

`push_all_post` SHALL run after the project and every extra checkout were pushed, with `CHECKOUTS` set.

#### Scenario: After every checkout

- **WHEN** a push ends
- **THEN** `push_all_post` runs once, after the last extra checkout, with `CHECKOUTS` holding them

### Requirement: Setup hooks

`setup_pre` SHALL run in `oshbx setup` before the profiles, and `setup_post` after them.
`secret NAME` runs for each credential of a profile.

#### Scenario: A credential provided first

- **WHEN** `oshbx setup` runs with a plugin that must provide a credential before the profiles are imported
- **THEN** its `setup_pre` runs before the first profile is imported

### Requirement: The image check hook

`image_built` SHALL run once, after the final image is built, for every agent and plugin that defines it.
A hook checks there that the image runs what it needs, and stops oshbx when it does not.

#### Scenario: One call per build

- **WHEN** the chain is built
- **THEN** `image_built` runs once on the final image, whatever the number of layers

### Requirement: The diagnose hook

`diagnose` SHALL run in `oshbx diagnose` after the core's checks.
For each link of its agent or plugin it prints `ok NAME` or `FAIL NAME: REMEDY`, and marks the failure.

#### Scenario: A plugin's link fails

- **WHEN** the `diagnose` hook of a plugin prints `FAIL  its tool: install it`
- **THEN** `oshbx diagnose` ends with status 1

### Requirement: What a hook may read

A hook SHALL be given these to read: `SANDBOX_NAME`, `TARGET`, `TOP`, `PREFIX`, `STATE`, `STATE_DIR`, `WORK`, `CMD`,
`AGENT`, `CHECKOUTS`, `PROFILE_ID`, `OSHBX_CFG`, `OPENSHELL_CFG`, `OSHBX_PLUGIN`, `OSHBX_PLUGIN_DIR`,
`IMAGE` and `INPUTS` (the final image and the hash of its inputs), and `osx` to call the OpenShell CLI.
`AGENT` is the agent chosen for the session, empty for every other command.

#### Scenario: The chosen agent

- **WHEN** the `session_pre` hook of the agent `claude` runs in a session of that agent
- **THEN** `AGENT` is `claude` and `CMD` is `session`

### Requirement: Helpers

A hook SHALL be able to call `sx [--] CMD [ARG...]` to run a command in the sandbox,
`rsh CMD [ARG...]` to run `oshbx_CMD` there, `up SRC PARENT` to upload a host directory into a sandbox directory,
`down SRC DST` to download from the sandbox, `log TEXT`, `work_dir`, `cp_follow SRC NAME STAGE`, `clean`,
and `die` when it is not captured.

#### Scenario: A message for the user

- **WHEN** a hook calls `log "tools installed"`
- **THEN** `==> tools installed` is printed

Two helpers SHALL do what every bundled agent and plugin needs.

`oshbx_runs [CMD]` SHALL run `CMD --version` in the final image with no network,
with CMD the agent or plugin of the hook when it is not given, and stop oshbx when it does not run.

#### Scenario: A tool of the layer

- **WHEN** the `image_built` hook of a plugin calls `oshbx_runs`
- **THEN** `<plugin> --version` ran in the final image, or oshbx stopped naming it

`oshbx_copy_in HOSTDIR NAME SANDBOXDIR [ENTRY...]` SHALL copy the entries ENTRY... of the host directory HOSTDIR,
following links, into a staging directory NAME and upload it into SANDBOXDIR, where it lands as `SANDBOXDIR/NAME`.
Without an entry, the whole directory.
Without HOSTDIR it SHALL do nothing.

#### Scenario: A directory of the host

- **WHEN** the `push_post` hook of a plugin calls `oshbx_copy_in` for a directory of the host with two entries
- **THEN** `SANDBOXDIR/NAME` in the sandbox holds a copy of those two entries, and of nothing else

### Requirement: The core names no tool

The entry point and the core SHALL name no agent and no tool: what is specific to one is in its plugin.

#### Scenario: The test suite checks it

- **WHEN** the test suite runs
- **THEN** it fails when the entry point or a core file names `opencode`, `claude` or `docker`

### Requirement: No isolation between plugins

Plugins share one shell with the core.
A plugin can break another, or the core, with a global of the same name: there is no isolation.
The README SHALL say so.

#### Scenario: The README says so

- **WHEN** the README's section on writing a plugin is read
- **THEN** it states that plugins share one shell with the core and that there is no isolation

### Requirement: A plugins directory of the project changes nothing

A `plugins` directory planted in the project checkout or in the sandbox SHALL NOT be loaded.

#### Scenario: A planted directory

- **WHEN** the project holds a `plugins/` directory with a `plugin.sh`
- **THEN** oshbx loads nothing from it

### Requirement: A named compute driver

A driver plugin MAY name the compute driver it is for,
with the value the gateway is set to. oshbx SHALL then provide
that plugin with every driver hook it does not define itself,
and a hook the plugin defines SHALL replace the one provided.
The hooks provided SHALL run the compute driver as the command,
name it in the driver configuration they pass to OpenShell and in what they say,
and offer `compute_driver_diagnose QUESTION` to its `diagnose` hook.
A hook MAY read `COMPUTE_DRIVER`.

#### Scenario: A plugin without hooks

- **WHEN** a plugin names a compute driver whose command answers like Docker, defines no driver hook,
  and a session starts
- **THEN** oshbx builds the image chain, prepares the volumes and prunes images through that command

#### Scenario: The key of the driver configuration

- **WHEN** a plugin names a compute driver and a sandbox is created with persisted volumes
- **THEN** the driver configuration oshbx passes is keyed by that name

#### Scenario: A hook of the plugin replaces one

- **WHEN** the plugin defines a driver hook
- **THEN** that hook runs in place of the one oshbx provides

#### Scenario: A driver without a name

- **WHEN** a plugin calls `oshbx_driver` without a name
- **THEN** it provides its own driver hooks, and one it does not define is not there
