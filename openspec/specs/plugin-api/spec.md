# plugin-api Specification

## Purpose

A plugin extends oshbx from its directory.
This document covers what it may declare while oshbx loads it, and the hooks and helpers it may use.

## Requirements

### Requirement: Anatomy of a plugin

A plugin SHALL be a directory with at least one of `plugin.sh`, `sandbox.sh`, `image/`,
`network.yaml` or `profile.yaml`.
It MAY hold a `sandbox.sh` with functions that run in the sandbox, an `image/` directory with an image layer,
a `network.yaml` with network rules, a `README.md`, and a `profile.yaml`, a provider profile of OpenShell.

#### Scenario: The smallest plugin

- **WHEN** a plugin directory holds `plugin.sh` and nothing else, or `image/`,
  `network.yaml` or `profile.yaml` and nothing else
- **THEN** it loads, and oshbx builds a layer when `image/` is present

#### Scenario: Everything

- **WHEN** a directory holds `plugin.sh`, `sandbox.sh`, `image/` and `network.yaml`
- **THEN** oshbx builds its layer and adds its rules to the policy

#### Scenario: A plugin that a profile alone doesn't make

- **WHEN** a directory of the plugins folder contains a file that is none of the five
- **THEN** oshbx stops and names the plugin, its directory and the five files

### Requirement: The plugin file declares without acting

`plugin.sh` is bash that oshbx sources for every command but `ls`, `halt` and `plugins`.
It SHALL declare and do nothing else.
Output and checks of the host belong in a hook.

#### Scenario: `ls` and `halt` skip it

- **WHEN** `oshbx ls`, `oshbx halt`, `oshbx plugins`, `oshbx plugins enable NAME`,
  `oshbx plugins disable NAME` or `oshbx plugins harness default NAME` runs
- **THEN** oshbx doesn't source `plugin.sh`

#### Scenario: Every other command loads it

- **WHEN** any other command runs
- **THEN** oshbx sources the `plugin.sh` of every plugin that is on before anything else

### Requirement: A harness registers its command

The `plugin.sh` of a harness SHALL call `oshbx_harness CMD [ARG...]`,
which registers the command a session of that harness runs.
A harness SHALL register one command, and a call with no command SHALL stop oshbx.

#### Scenario: A command with arguments

- **WHEN** a harness calls `oshbx_harness claude --sandbox`
- **THEN** `oshbx <that harness>` runs `claude --sandbox` in the sandbox

#### Scenario: No command

- **WHEN** a plugin has the line of the `harness` group but doesn't register a command
- **THEN** oshbx stops before anything runs and names the plugin

### Requirement: Names

Functions and globals of a plugin SHALL start with its name, and its hooks SHALL have the names `<plugin>_<hook>`,
with each `-` of the name as `_`.

#### Scenario: A hook exists

- **WHEN** the plugin `my-tool` defines `my_tool_diagnose`
- **THEN** `oshbx diagnose` calls it

### Requirement: Declarations

While oshbx sources `plugin.sh`, a plugin MAY call `oshbx_harness CMD [ARG...]`, `oshbx_driver [COMPUTE_DRIVER]`,
`oshbx_mount VOLUME DIR [ro]` and `oshbx_persist DIR`.
A harness SHALL NOT call `oshbx_driver`, and at most one driver plugin SHALL be on.
A declaration that is incomplete, or that repeats one made before, SHALL stop oshbx and print the two.
A name with a blank or a quote, or a directory that is not absolute or has a blank, SHALL stop oshbx,
which prints the value.

#### Scenario: A directory persisted twice

- **WHEN** two declarations persist the same directory
- **THEN** oshbx stops and names the two

#### Scenario: A mode that is not allowed

- **WHEN** a hook calls `oshbx_mount` with a third argument other than `ro`
- **THEN** oshbx stops and prints the form `oshbx_mount VOLUME DIR [ro]`

#### Scenario: A name with a blank in it

- **WHEN** a plugin calls `oshbx_mount` or `oshbx_persist` with a name or a directory that contains a blank or a quote
- **THEN** oshbx stops and names the value

#### Scenario: A name of a compute driver that is not one

- **WHEN** a plugin calls `oshbx_driver` with a name that is not a lowercase letter, then lowercase letters,
  digits and `-`
- **THEN** oshbx stops and names the value

#### Scenario: A suffix

- **WHEN** a plugin calls `oshbx_persist` with a second argument
- **THEN** oshbx stops and prints the form `oshbx_persist DIR`

### Requirement: Sandbox fragments

A `sandbox.sh` SHALL be POSIX sh that defines functions `oshbx_<command>` and nothing that runs while it's read.
It runs as the user of the sandbox, and oshbx sends it as text on every call.

#### Scenario: A plugin's sandbox command

- **WHEN** a hook calls `rsh tools /sandbox/repo`
- **THEN** `oshbx_tools` runs in the sandbox with `/sandbox/repo` as its argument

### Requirement: Hooks run in name order

The hooks of every plugin that is on SHALL run as one list, in name order.
While one runs, `OSHBX_PLUGIN` and `OSHBX_PLUGIN_DIR` SHALL name the plugin it belongs to.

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

oshbx captures the `credential` and `checkouts` hooks: each SHALL return a status and never call `die`,
which would end the capture alone.
Each runs with `set -e` off, so it checks its own steps.

#### Scenario: A captured hook fails

- **WHEN** a `checkouts` hook returns 1
- **THEN** oshbx warns, leaves out its checkouts, and goes on

### Requirement: push_post is part of the upload

`push_post` SHALL run after the upload and before oshbx records the pushed tree.
What it writes under the checkout is part of the upload.

#### Scenario: A file added by a plugin

- **WHEN** a plugin writes a file under the checkout in `push_post`
- **THEN** that file is in the tree recorded as the base of the next pull

### Requirement: push_all_post

`push_all_post` SHALL run after oshbx has pushed the project and every extra checkout, with `CHECKOUTS` set.

#### Scenario: After every checkout

- **WHEN** a push ends
- **THEN** `push_all_post` runs once, after the last extra checkout, with `CHECKOUTS` holding them

### Requirement: Setup hooks

`setup_pre` SHALL run in `oshbx setup` before the profiles, and `setup_post` after them.
`credential NAME` runs for each credential of a profile, for the default credential plugin alone.

#### Scenario: A credential provided first

- **WHEN** `oshbx setup` runs with a plugin that must provide a credential before oshbx imports the profiles
- **THEN** its `setup_pre` runs before oshbx imports the first profile

### Requirement: The image check hook

After oshbx builds the final image, `image_built` SHALL run once.
The plugins that define the hook get that one call.
A hook checks there that the image runs what it needs, and stops oshbx when it doesn't.

#### Scenario: One call per build

- **WHEN** oshbx builds the chain
- **THEN** `image_built` runs once on the final image, whatever the number of layers

### Requirement: The diagnose hook

`diagnose` SHALL run in `oshbx diagnose` after the core's checks.
For each link of its plugin it prints `ok NAME` or `FAIL NAME: REMEDY`, and marks the failure.

#### Scenario: A plugin's link fails

- **WHEN** the `diagnose` hook of a plugin prints `FAIL  its tool: install it`
- **THEN** `oshbx diagnose` ends with status 1

### Requirement: Helpers

A hook SHALL be able to call `sx [--] CMD [ARG...]` to run a command in the sandbox,
`rsh CMD [ARG...]` to run `oshbx_CMD` there, `up SRC PARENT` to upload a host directory into a sandbox directory,
`down SRC DST` to download from the sandbox, `log TEXT`, `work_dir`, `cp_follow SRC NAME STAGE`, `clean`,
and `die` when it's not captured.

#### Scenario: A message for the user

- **WHEN** a hook calls `log "tools installed"`
- **THEN** oshbx prints `==> tools installed`

Two helpers SHALL do what every bundled plugin needs.

`oshbx_runs [CMD]` SHALL run `CMD --version` in the final image with no network,
with CMD the plugin of the hook when it's not given, and stop oshbx when it doesn't run.

#### Scenario: A tool of the layer

- **WHEN** the `image_built` hook of a plugin calls `oshbx_runs`
- **THEN** `<plugin> --version` ran in the final image, or oshbx stopped naming it`

`oshbx_copy_in HOSTDIR NAME SANDBOXDIR [ENTRY...]` SHALL copy the entries `ENTRY...` of the host directory HOSTDIR,
following links, into a staging directory NAME and upload it into SANDBOXDIR,
where oshbx places it as `SANDBOXDIR/NAME`.
Without an entry, the whole directory.
Without HOSTDIR it SHALL do nothing.

#### Scenario: A directory of the host

- **WHEN** the `push_post` hook of a plugin calls `oshbx_copy_in` for a directory of the host with two entries
- **THEN** `SANDBOXDIR/NAME` in the sandbox contains a copy of those two entries and of nothing else

### Requirement: The core refers to no tool

The entry point and the core SHALL refer to no harness and no tool: what's specific to one is in its plugin.

#### Scenario: The test suite checks it

- **WHEN** the test suite runs
- **THEN** it fails when the entry point or a core file names `opencode`, `claude` or `docker`

### Requirement: No isolation between plugins

Plugins share one shell with the core.
A plugin can break another plugin or the core with a global of the same name: there is no isolation.
The README SHALL say so.

#### Scenario: The README says so

- **WHEN** a user reads the README's section on writing a plugin
- **THEN** it states that plugins share one shell with the core and that there is no isolation

### Requirement: A plugins directory of the project has no effect

oshbx SHALL NOT load a `plugins` directory planted in the project checkout or in the sandbox.

#### Scenario: A planted directory

- **WHEN** the project holds a `plugins/` directory with a `plugin.sh`
- **THEN** oshbx loads nothing from it

### Requirement: A named compute driver

A driver plugin MAY name the compute driver it's for,
with the value the gateway uses. oshbx SHALL then provide that plugin with every driver hook it doesn't define itself,
and a hook the plugin defines SHALL replace the one provided.
The hooks provided SHALL run the compute driver as the command,
name it in the driver configuration they pass to OpenShell and in what they say,
and offer `compute_driver_diagnose QUESTION` to its `diagnose` hook.
A hook MAY read `COMPUTE_DRIVER`.

#### Scenario: A plugin without hooks

- **WHEN** a session starts with a plugin that declares a compute driver whose command answers like Docker
  and defines no driver hook
- **THEN** oshbx builds the image chain and prepares the volumes a plugin mounts through that command,
  and it prunes images through it as well

#### Scenario: The key of the driver configuration

- **WHEN** a plugin declares a compute driver and oshbx creates a sandbox for a plugin that mounts a volume
- **THEN** oshbx keys the driver configuration it passes by that name

#### Scenario: A hook of the plugin replaces one

- **WHEN** the plugin defines a driver hook
- **THEN** that hook runs in place of the one oshbx provides

#### Scenario: A driver without a name

- **WHEN** a plugin calls `oshbx_driver` without a name
- **THEN** it provides its own driver hooks, and one it doesn't define isn't there

### Requirement: Groups

The groups SHALL be `harness` and `credential`.
A plugin SHALL join the `harness` group by a line of its `plugin.sh` that calls `oshbx_harness`,
and the `credential` group by a line of it that defines `<name>_credential()`, the name of the plugin with `-` as `_`.
Every other plugin is of no group. oshbx SHALL tell the group of a plugin from those lines alone,
without sourcing the file, where it lists plugins and where a default is set.

#### Scenario: A harness the user wrote

- **WHEN** the plugins folder of the configuration holds `codex`,
  a plugin the user wrote whose `plugin.sh` calls `oshbx_harness codex`
- **THEN** `oshbx plugins` lists `codex` under `harness`, `oshbx codex` starts a session of it,
  and the completions offer it as the first word and after `plugins harness default`

#### Scenario: A credential plugin the user wrote

- **WHEN** the plugins folder of the configuration holds `vault`,
  a plugin the user wrote that defines `vault_credential`
- **THEN** `oshbx plugins` lists `vault` under `credential`, and `oshbx plugins credential default vault` sets it

### Requirement: session_pre runs for the chosen harness alone

`session_pre` SHALL run in a session, before oshbx builds or pushes anything,
for the harness chosen for that session and for every plugin that is no harness.
The hooks of the other harnesses SHALL not run.

#### Scenario: The hook of the other harness

- **WHEN** a session of the harness `a` starts and the harness `b` is on
- **THEN** `a_session_pre` runs, `b_session_pre` doesn't, and the `session_pre` of every other plugin runs

### Requirement: Variables a hook reads

A hook SHALL have these variables to read: `SANDBOX_NAME`, `TARGET`, `TOP`, `PREFIX`, `STATE`, `STATE_DIR`, `WORK`,
`CMD`, `HARNESS`, `CHECKOUTS`, `PROFILE_ID`, `OSHBX_CFG`, `OPENSHELL_CFG`, `OSHBX_PLUGIN`, `OSHBX_PLUGIN_DIR`,
`IMAGE` and `INPUTS` (the final image and the hash of its inputs), and `osx` to call OpenShell.
`HARNESS` is the harness chosen for the session, empty for every other command.

#### Scenario: The chosen harness

- **WHEN** the `session_pre` hook of the harness `claude` runs in a session of that harness
- **THEN** `HARNESS` is `claude` and `CMD` is `session`

### Requirement: Removals come before installs

In a push, `push_clean` SHALL run for every plugin that is on right after the upload, then their `push_post`.
Neither runs for an extra checkout.
A plugin removes in `push_clean` what it installs in `push_post`.

#### Scenario: Two harnesses, one path

- **WHEN** the harness `a` removes a path in `push_clean` and the harness `b` copies its configuration to
  that path in `push_post`
- **THEN** the configuration of `b` is in the sandbox after the push
