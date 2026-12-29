# plugin-api Specification

## Purpose

A plugin extends oshbx from its directory.
This document covers what it may declare while oshbx loads it, and the hooks and helpers it may use.

## Requirements

### Requirement: Anatomy of a plugin

A plugin SHALL be a directory with at least one of `plugin.conf`, `plugin.sh`, `sandbox.sh`, `image/`,
`network.yaml` or `profile.yaml`.
It MAY hold a `plugin.conf` with its declarations, a `plugin.sh` with its hooks,
a `sandbox.sh` with functions that run in the sandbox, an `image/` directory with an image layer,
a `network.yaml` with network rules, a `README.md`, and a `profile.yaml`, a provider profile of OpenShell.
A drop-in directory, `<name>.d/` beside the plugins, is no plugin.

#### Scenario: The smallest plugin

- **WHEN** a plugin directory holds `plugin.conf` and nothing else, or `plugin.sh`, or `sandbox.sh`, or `image/`,
  `network.yaml` or `profile.yaml` and nothing else
- **THEN** it loads, and oshbx builds a layer when `image/` is present

#### Scenario: Everything

- **WHEN** a directory holds `plugin.conf`, `plugin.sh`, `sandbox.sh`, `image/` and `network.yaml`
- **THEN** oshbx builds its layer and adds its rules to the policy

#### Scenario: A plugin that a profile alone doesn't make

- **WHEN** a directory of the `plugins/` of the configuration folder holds none of the six files
- **THEN** oshbx stops and names the plugin, its directory and the six files

### Requirement: A harness registers its command

The `plugin.conf` of a harness SHALL hold `harness CMD [ARG...]`,
which registers the command a session of that harness runs.
A harness SHALL register one command, SHALL NOT hold a `driver` line, and a line with no command SHALL stop oshbx.

#### Scenario: A command with arguments

- **WHEN** the conf of a harness holds `harness claude --sandbox`
- **THEN** `oshbx <that harness>` runs `claude --sandbox` in the sandbox

#### Scenario: No command

- **WHEN** the conf of a harness has the line `harness` alone
- **THEN** oshbx stops before anything runs and names the plugin

### Requirement: Names

Functions and globals of a plugin SHALL start with its name, and its hooks SHALL have the names `<plugin>_<hook>`,
with each `-` of the name as `_`.

#### Scenario: A hook exists

- **WHEN** the plugin `my-tool` defines `my_tool_diagnose`
- **THEN** `oshbx diagnose` calls it

### Requirement: Sandbox fragments

A `sandbox.sh` SHALL be POSIX sh that defines functions `oshbx_<command>` and nothing that runs while it's read.
It runs as the user of the sandbox, and oshbx sends it as text on every call.

#### Scenario: A plugin's sandbox command

- **WHEN** a hook calls `rsh tools /sandbox/repo`
- **THEN** `oshbx_tools` runs in the sandbox with `/sandbox/repo` as its argument

### Requirement: Hooks run in name order

The hooks of every plugin that is on SHALL run as one list.
The bundled plugins come first and those of the configuration folder after, in name order within each.
What oshbx runs for the lines of a plugin's conf and drop-ins SHALL run in the phase of the hooks it replaces,
with that plugin: its hook, then its lines.
The layers of the image chain SHALL go in that order too.
While one runs, `OSHBX_PLUGIN` and `OSHBX_PLUGIN_DIR` SHALL name the plugin it belongs to.

#### Scenario: Its own plugin

- **WHEN** a hook of the plugin loaded second runs
- **THEN** `OSHBX_PLUGIN` names that plugin, not the last one loaded

#### Scenario: One from the configuration folder

- **WHEN** `claude` is on from the configuration folder, `opencode` and `skills` from the bundle, and a push runs
- **THEN** their `clean` lines run in the order `opencode`, `skills`, `claude`,
  and the layers of those with one are stacked that way

#### Scenario: A hook after a copy

- **WHEN** the plugin `mine`, of the configuration folder, defines a `push_post` hook and `claude` has a `copy` line
- **THEN** the hook of `mine` runs after the copy of `claude`

### Requirement: A failing hook ends the command

A hook that fails SHALL end the command as inline code would.
When it does, oshbx SHALL name the plugin and the hook that failed.
What must not stop a session SHALL warn and return 0.

#### Scenario: A hook fails

- **WHEN** the `push_post` hook of a plugin returns 1
- **THEN** the command ends with an error and no later step runs

#### Scenario: A hook that fails names its plugin

- **WHEN** the `diagnose` hook of `docker` returns 1
- **THEN** the output ends with an error that names `docker` and `diagnose`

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
For each `check_image CMD` line, oshbx SHALL run `CMD --version` in the final image with no network.
A check stops oshbx when the image doesn't run what it needs.

#### Scenario: One call per build

- **WHEN** oshbx builds the chain
- **THEN** `image_built` runs once on the final image, whatever the number of layers

#### Scenario: A check of a conf

- **WHEN** the conf of `github` holds `check_image gh` and oshbx builds the final image
- **THEN** `gh --version` ran in it, with no network

#### Scenario: A check that fails

- **WHEN** the image doesn't run `gh --version` and the conf of `github` holds `check_image gh`
- **THEN** oshbx stops and names `github`

### Requirement: The diagnose hook

`diagnose` SHALL run in `oshbx diagnose` after the core's checks, and then the `diagnose URL` lines of each conf.
For each link of its plugin it prints `ok NAME` or `FAIL NAME: REMEDY`, and marks the failure.

#### Scenario: A plugin's link fails

- **WHEN** the `diagnose` hook of a plugin prints `FAIL  its tool: install it`
- **THEN** `oshbx diagnose` ends with status 1

### Requirement: Helpers

A hook SHALL be able to call `sx [--] CMD [ARG...]` to run a command in the sandbox,
`rsh CMD [ARG...]` to run `oshbx_CMD` there, `log TEXT`, `work_dir`, `cp_follow SRC NAME STAGE`, `clean`,
and `die` when it's not captured.
It SHALL NOT upload or download by itself: `up` and `down` are not helpers a hook uses.

#### Scenario: A message for the user

- **WHEN** a hook calls `log "tools installed"`
- **THEN** oshbx prints `==> tools installed`

Two helpers SHALL do what every bundled plugin needs.

`oshbx_runs [CMD]` SHALL run `CMD --version` in the final image with no network,
with CMD the plugin of the hook when it's not given, and stop oshbx when it doesn't run.

#### Scenario: A tool of the layer

- **WHEN** the `image_built` hook of a plugin calls `oshbx_runs`
- **THEN** `<plugin> --version` ran in the final image, or oshbx stopped naming it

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

A plugin with a `plugin.sh` shares one shell with the core, with no isolation between plugins:
it can break another plugin or the core with a global of the same name, and it reads what the user can read.
A plugin without `plugin.sh` has no code of its own: oshbx does what its conf declares,
which runs the command of a `driver` line or builds a layer on its daemon.
The README SHALL say so, and give the bundled plugins that have a `plugin.sh`.

#### Scenario: The README says so

- **WHEN** a user reads the README's section on writing a plugin
- **THEN** it states that a plugin with a `plugin.sh` shares one shell with the core and
  that the core doesn't isolate plugins, and it gives the bundled plugins that have one

### Requirement: A plugins directory of the project has no effect

oshbx SHALL NOT load a `plugins` directory planted in the project checkout or in the sandbox.

#### Scenario: A planted directory

- **WHEN** the project holds a `plugins/` directory with a `plugin.sh`
- **THEN** oshbx loads nothing from it

### Requirement: A named compute driver

A driver plugin MAY name the compute driver it's for,
with a `driver NAME` line of its conf. oshbx SHALL then provide
that plugin with every driver hook it doesn't define itself,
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

- **WHEN** the conf of a plugin has `driver` alone
- **THEN** oshbx stops and prints the line

### Requirement: Groups

The groups SHALL be `harness` and `credential`.
A plugin SHALL join the `harness` group by a `harness` line of its `plugin.conf`,
and the `credential` group by a line of its `plugin.sh` that defines `<name>_credential()`,
with or without the word `function` before the name, the name of the plugin with `-` as `_`.
Every other plugin is of no group. oshbx SHALL tell the group of a plugin from those lines alone,
without sourcing the file, where it lists plugins and where a default is set.

#### Scenario: A harness the user wrote

- **WHEN** the `plugins/` of the configuration folder holds `codex`,
  a plugin the user wrote whose `plugin.conf` holds `harness codex`
- **THEN** `oshbx plugins` lists `codex` under `harness`, `oshbx codex` starts a session of it,
  and the completions offer it as the first word and after `plugins harness default`

#### Scenario: A credential plugin the user wrote

- **WHEN** the `plugins/` of the configuration folder holds `vault`,
  a plugin the user wrote that defines `vault_credential`
- **THEN** `oshbx plugins` lists `vault` under `credential`, and `oshbx plugins credential default vault` sets it

#### Scenario: Defined with the word function

- **WHEN** the `plugin.sh` of `vault` has the line `function vault_credential() {`
- **THEN** `oshbx plugins` lists `vault` under `credential`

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

In a push, oshbx SHALL run, for every plugin that is on and right after the upload, plugin by plugin in load order,
the `push_clean` hook and the `clean` lines of each; then, plugin by plugin in the same order, the `push_post` hook,
the `copy` lines and the `after_push` lines of each.
None runs for an extra checkout.
A plugin removes in its clean-up what it installs after it.

#### Scenario: Two harnesses, one path

- **WHEN** the harness `a` removes a path in its clean-up and the harness `b` copies its configuration to
  that path afterwards
- **THEN** the configuration of `b` is in the sandbox after the push

### Requirement: The conf is data

A plugin MAY hold a `plugin.conf` with its declarations.
It SHALL be lines of `KEY VALUE...`.
A line whose first character other than a blank is `#` is a comment, and a blank line is nothing.
Elsewhere `#` is a character of the value. oshbx SHALL read it for every command but `ls`, `halt`, `plugins`, `help`,
`-v` and `completion`, and never source or evaluate it.
The overview greps it and parses nothing.
The drop-ins of a plugin are read the same way.

#### Scenario: Nothing of it runs

- **WHEN** a conf holds `copy $(touch /tmp/x) /sandbox/x`
- **THEN** nothing runs, and oshbx stops naming the plugin, the file and the line

#### Scenario: A hash in a sentence

- **WHEN** a conf holds `instruct Ask in #dev before you change a build file`
- **THEN** the instruction is `Ask in #dev before you change a build file`

#### Scenario: A conf that is refused

- **WHEN** the conf of a plugin that is on has a key oshbx doesn't know and `oshbx plugins disable` runs with its name
- **THEN** `config` no longer says the plugin is on

#### Scenario: A conf without a preamble

- **WHEN** the first line of a conf is `description The tools of a repository`
- **THEN** oshbx reads the conf, asking for no format and no version

### Requirement: The plugin file holds hooks alone

`plugin.sh` is bash that oshbx sources for every command but `ls`, `halt`, `plugins`, `help`, `-v` and `completion`.
It SHALL define the hooks of the plugin and do nothing else.
Output and checks of the host belong in a hook.

#### Scenario: `ls` and `halt` skip it

- **WHEN** `oshbx ls`, `oshbx halt`, `oshbx plugins`, `oshbx plugins enable NAME`, `oshbx plugins disable NAME`,
  `oshbx plugins harness default NAME`, `oshbx help`, `oshbx --version` or `oshbx completion bash` runs
- **THEN** oshbx doesn't source `plugin.sh`

#### Scenario: Every other command loads it

- **WHEN** any other command runs
- **THEN** oshbx sources the `plugin.sh` of every plugin that is on before anything else

#### Scenario: A plugin without one

- **WHEN** a plugin that is on has no `plugin.sh`
- **THEN** it loads, and nothing of its own runs on the host: oshbx does what the conf declares

### Requirement: The keys of the conf

The keys SHALL be `description TEXT...`, `harness CMD [ARG...]`, `driver NAME`, `persist DIR`, `cache DIR`,
`mount VOLUME DIR [ro]`, `copy HOSTDIR SANDBOXDIR [ENTRY...]`, `credential VAR PATH`, `clean FN`,
`after_push FN [ARG...]`, `check_image CMD`, `instruct TEXT...` and `diagnose URL [TEXT...]`.
`description`, `harness` and `driver` SHALL be there once at most.
The other keys may repeat.

#### Scenario: A line that is there twice

- **WHEN** a conf holds two `driver` lines
- **THEN** oshbx stops and prints the two lines

### Requirement: The lines of a key that repeats

oshbx SHALL run the lines of a key that repeats in the order of the files: the conf of the plugin,
then its `*.conf` drop-ins in name order.

#### Scenario: Several commands

- **WHEN** a conf holds two `after_push` lines
- **THEN** oshbx runs both, in the order of the file

### Requirement: A line the conf refuses

A key oshbx doesn't know, a missing value or an extra word SHALL stop oshbx before anything runs,
which gives the plugin, the file and the line.
A key alone on a line is a missing value in a `plugin.conf`.

#### Scenario: A key that isn't known

- **WHEN** a conf holds `sandbox /sandbox/repo`
- **THEN** oshbx stops and names the key `sandbox`

#### Scenario: A key alone

- **WHEN** the `plugin.conf` of a plugin holds `clean` alone
- **THEN** oshbx stops and names the plugin, the file and the line

#### Scenario: A mode that is not allowed

- **WHEN** a conf holds `mount shared-tools /mnt/tools rw`
- **THEN** oshbx stops and prints the form `mount VOLUME DIR [ro]`

#### Scenario: A word the key doesn't take

- **WHEN** a conf holds `driver docker extra`
- **THEN** oshbx stops and prints the line

### Requirement: A driver line

The name after `driver` SHALL be a lowercase letter, then lowercase letters, digits and `-`,
and at most one plugin with a `driver` line SHALL be on.

#### Scenario: A name that is not one

- **WHEN** a conf holds `driver Docker_Desktop`
- **THEN** oshbx stops and names the value

#### Scenario: Two on

- **WHEN** the plugins `docker` and `podman` are both on
- **THEN** oshbx stops before anything runs, names the two and says to run `oshbx plugins disable NAME`

### Requirement: Values the conf expands

Before oshbx uses a value, it SHALL expand `$NAME`, `${NAME}` and `${NAME:-default}` alone,
with a `~` expanded at the start of the value and at the start of the default.
A variable that isn't set SHALL make the value empty, as the shell does.
`$$` SHALL be a literal `$`.
A `$` in another form SHALL stop oshbx, which prints the value and says what it can't expand.
A quote and a backtick are characters of the value.
A path that isn't absolute after the expansion SHALL stop it the same way.

#### Scenario: A directory that moved

- **WHEN** a conf holds `copy ${XDG_CONFIG_HOME:-~/.config}/mine /sandbox/.config/mine`
- **THEN** the source is `$XDG_CONFIG_HOME/mine` when the variable is set, and `~/.config/mine` otherwise

#### Scenario: A blank where a path is

- **WHEN** a conf holds `persist $MISSING/tools` and `MISSING` isn't set
- **THEN** oshbx stops and prints the line

#### Scenario: An apostrophe

- **WHEN** a conf holds `instruct Don't guess a version; ask.`
- **THEN** the instruction is `Don't guess a version; ask.`

#### Scenario: A literal dollar

- **WHEN** a conf holds `instruct A call costs $$5`
- **THEN** the instruction is `A call costs $5`

#### Scenario: A value in quotes

- **WHEN** a conf holds `copy "~/.config/mine" /sandbox/mine`
- **THEN** oshbx stops and says that a value isn't quoted

### Requirement: Commands in the sandbox

`clean FN` and `after_push FN [ARG...]` SHALL name a function `oshbx_FN` of the plugin's `sandbox.sh`
or of a `*.sh` drop-in of its drop-in directory.
FN SHALL be the plugin's name, or that name,
`_` and more. oshbx SHALL run them in the sandbox where it runs the hooks `push_clean` and `push_post`,
with the arguments expanded on the host, where `$TARGET` and the other variables of a hook are set.

#### Scenario: The tools of a repository

- **WHEN** the conf of `mise` holds `after_push mise $TARGET`
- **THEN** `oshbx_mise /sandbox/repo` runs in the sandbox after the upload of each push

#### Scenario: A function of another plugin

- **WHEN** the conf of `mine` holds `clean opencode_clean`
- **THEN** oshbx stops and prints the line

#### Scenario: A name that starts like the plugin

- **WHEN** the conf of a plugin `open` holds `clean opencode_clean`
- **THEN** oshbx stops and prints the line

#### Scenario: Without the function

- **WHEN** the plugin has no `sandbox.sh` and no `*.sh` drop-in, or none defines such a function
- **THEN** oshbx stops and names the plugin and the function

### Requirement: A command of the conf that fails

When `clean` fails, oshbx SHALL stop the push,
and the error SHALL say to run the command again or `oshbx plugins disable NAME`, with NAME the plugin.
When `after_push` fails, oshbx SHALL print what the sandbox said, warn, and go on.

#### Scenario: The tools don't install

- **WHEN** `oshbx_mise` fails in the sandbox
- **THEN** oshbx warns and the push goes on

#### Scenario: The removal fails

- **WHEN** `oshbx_claude_clean` fails in the sandbox
- **THEN** the push stops with the error, nothing is copied into its place,
  and the error names `oshbx plugins disable claude`

### Requirement: A copy of the host

`copy HOSTDIR SANDBOXDIR [ENTRY...]` SHALL copy the entries `ENTRY...` of the host directory HOSTDIR, following links,
into `SANDBOXDIR`, and every entry of HOSTDIR when none is named.
It SHALL run in the place of `push_post`, after every clean-up.
Without HOSTDIR, oshbx SHALL warn that the sandbox runs without it and go on.

#### Scenario: Two entries

- **WHEN** the conf holds `copy ~/.config/mine /sandbox/.config a.toml b.toml` and the host has both
- **THEN** `/sandbox/.config/a.toml` and `/sandbox/.config/b.toml` are in the sandbox,
  without any other entry of that directory

#### Scenario: The whole directory

- **WHEN** the conf holds `copy ~/.agents/skills /sandbox/.agents/skills` and the host has it
- **THEN** every entry of `~/.agents/skills` is under `/sandbox/.agents/skills`

#### Scenario: A directory into the one of its name

- **WHEN** the conf holds `copy ~/.codex /sandbox/.local/share/codex` and the host has `~/.codex/config.toml`
- **THEN** that file is at `/sandbox/.local/share/codex/config.toml`

#### Scenario: Without the directory

- **WHEN** the host has no `~/.config/mine`
- **THEN** oshbx warns that the sandbox runs without it, and the push goes on

### Requirement: What a copy may read

The source of `copy` SHALL be a directory below the home directory of the user, after the expansion:
never the home directory itself.
It SHALL never be `~/.ssh`, `~/.gnupg`, `~/.aws` or `~/.password-store`,
a configuration folder of OpenShell or of oshbx, the folder of the state of oshbx,
nor a directory that contains one of them. oshbx SHALL follow a link in the path of the source before it checks,
stop before anything runs, and print what it refuses, naming the source.

#### Scenario: The home directory

- **WHEN** a conf holds `copy ~ /sandbox/home`
- **THEN** oshbx stops and prints the line

#### Scenario: A secret store

- **WHEN** a conf holds `copy ~/.ssh /sandbox/.ssh`
- **THEN** oshbx stops and prints the line

#### Scenario: A directory outside the home

- **WHEN** a conf holds `copy /etc /sandbox/etc`
- **THEN** oshbx stops and prints the line

#### Scenario: A directory that contains one

- **WHEN** a conf holds `copy ${XDG_CONFIG_HOME:-$HOME/.config} /sandbox/.config`
- **THEN** oshbx stops and prints the line

#### Scenario: A link to a secret store

- **WHEN** a conf holds `copy ~/.config/mine /sandbox/mine` and `~/.config/mine` is a link to `~/.ssh`
- **THEN** oshbx stops and prints the line

#### Scenario: The configuration of OpenShell

- **WHEN** `XDG_CONFIG_HOME` is `~/.config-elsewhere`
  and a conf holds `copy ~/.config-elsewhere/openshell /sandbox/openshell`
- **THEN** oshbx stops and prints the line

#### Scenario: What the refusal names

- **WHEN** the drop-in `10-copy.conf` of `mine` holds `copy ~/.ssh /sandbox/.ssh`
- **THEN** oshbx stops and prints the line, the path `/home/me/.ssh`, `10-copy.conf` and `oshbx plugins disable mine`

### Requirement: A path of the conf

A path of `persist`, `cache`, `copy`, `credential` and `mount` SHALL be absolute and canonical after the expansion:
every segment of it is a name other than `.` or `..`, and none of them is empty.
The path ends without a slash.
An `ENTRY` of `copy` SHALL be a name alone: no slash, `.` or `..`.
Another form SHALL stop oshbx before anything runs, which prints the line.

#### Scenario: A parent directory

- **WHEN** a conf holds `persist /sandbox/../etc`
- **THEN** oshbx stops before anything runs and prints the line

#### Scenario: An entry that climbs

- **WHEN** a conf holds `copy ~/.config/mine /sandbox/mine ../../.ssh`
- **THEN** oshbx stops before anything runs and prints the line

### Requirement: Directories that overlap

A directory a conf persists or caches SHALL NOT contain, or sit in, one that a conf persists,
caches or mounts. oshbx SHALL stop before anything runs and print the lines.

#### Scenario: One in another

- **WHEN** the conf of `mine` holds `persist /sandbox/.local/share`
  and the conf of `codex` holds `persist /sandbox/.local/share/codex`
- **THEN** oshbx stops and prints the two lines

#### Scenario: Over a mounted volume

- **WHEN** a conf holds `persist /sandbox/tools` and another holds `mount vol /sandbox/tools`
- **THEN** oshbx stops and prints the two lines

### Requirement: A diagnose URL

`diagnose URL [TEXT...]` SHALL make oshbx check, in `oshbx diagnose`, that an HTTP request to the URL gets a response.
It SHALL print `ok NAME` or `FAIL NAME: REMEDY`,
with NAME the plugin and a remedy made of TEXT and of the way to turn the plugin off.
The URL SHALL be `http` or `https` at an address that is loopback, private, link-local or unique-local:
another one SHALL stop oshbx before anything runs.

#### Scenario: The link is up

- **WHEN** `oshbx diagnose` runs and the URL answers
- **THEN** its output has `ok    docker-mcp`, and this check isn't what makes it fail

#### Scenario: The link is down

- **WHEN** `oshbx diagnose` runs and nothing answers at `http://127.0.0.1:8811/health`
- **THEN** its output has `FAIL  docker-mcp:` and the remedy, and its exit status is 1

#### Scenario: An address on the internet

- **WHEN** a conf holds `diagnose https://example.com/health`
- **THEN** oshbx stops before anything runs and prints the line

### Requirement: The lock descriptors of host code

The hooks of a plugin run in the shell of oshbx,
which holds the sync lock on descriptor 7 and a session its lock on descriptor 9.
A process a hook starts inherits both unless the hook closes them.
The documentation of host code SHALL say so.

#### Scenario: The documentation says so

- **WHEN** someone reads the page on writing a plugin
- **THEN** it names descriptors 7 and 9,
  and says that a hook closes them for a process that keeps running after the command

### Requirement: A drop-in directory

The `plugins/` of the configuration folder MAY hold `<name>.d/`, the drop-in directory of the plugin `<name>`: `*.conf`,
`*.sh` and `*.yaml` files, a `*.plugin.sh` file, an `image/` directory and a `profile.yaml`,
that apply to that plugin in effect, after its own files.
A `*.yaml` has network rules, as `sandbox-policy` says.
`profile.yaml` is a profile, as `A profile drop-in` says.
`*.plugin.sh` defines hooks of the host, as `A host drop-in` says.
`image/` is a layer, as `sandbox-image` says.
A name that starts with `.` or `#`, or ends with `~`, is nothing; anything else SHALL stop oshbx, naming the plugin,
the directory and the file.
A directory other than `image` SHALL stop oshbx the same way.
A drop-in directory SHALL turn nothing on, and do nothing for a plugin that is off.

#### Scenario: A file that is no drop-in

- **WHEN** the drop-in directory of `docker-mcp` holds `README.md`
- **THEN** oshbx stops before anything runs, names the file and says that a drop-in ends in `.conf`, `.sh` or `.yaml`

#### Scenario: A plugin that is off

- **WHEN** the drop-in directory of `mise` holds a drop-in and `mise` is off
- **THEN** nothing of it is read, oshbx warns nothing,
  and `oshbx plugins` doesn't give a line to a plugin for the directory

#### Scenario: A name that starts with a dot

- **WHEN** the drop-in directory of `mise` holds `.DS_Store`, `#20-mine.conf`, `20-mine.conf~` and a drop-in
- **THEN** oshbx goes on as if the first three files weren't there

#### Scenario: A directory in it

- **WHEN** the drop-in directory of `mise` holds a directory `image` with a `Dockerfile`
- **THEN** oshbx builds it as a layer right after the layer of `mise`, and doesn't stop

#### Scenario: Another directory in it

- **WHEN** the drop-in directory of `mise` holds a directory `layers`
- **THEN** oshbx stops before anything runs and names it

### Requirement: A drop-in directory that names no plugin

A drop-in directory whose name is no plugin SHALL make oshbx warn once, naming the directory and the fix:
rename it to `<plugin>.d` or remove it.
`oshbx plugins` SHALL say it too.

#### Scenario: A name that is no plugin

- **WHEN** the `plugins/` of the configuration folder holds `docker-mc.d` with a drop-in
- **THEN** oshbx warns once that `docker-mc.d` is not the drop-in directory of a plugin,
  and says to rename it or remove it

### Requirement: A conf drop-in

A `*.conf` of a drop-in directory SHALL hold lines in the grammar of `plugin.conf`, without `harness` or `driver`:
it never changes what the plugin is.
A line adds to the lines of the conf.
A `description` line replaces its.
A key that may repeat, alone on a line, resets it: every line of that key read before is dropped.
`network` alone resets the network rules, as `sandbox-policy` says.
Every refusal of the conf applies, naming the drop-in.

#### Scenario: A line added

- **WHEN** the drop-in directory of `claude` holds `20-notes.conf` with `instruct Keep notes under /sandbox/notes`
- **THEN** that line counts as the plugin's own, after the lines of its conf

#### Scenario: A key reset

- **WHEN** the drop-in directory of `docker-mcp` holds `10-no-mount.conf` with the line `mount` alone
- **THEN** `docker-mcp` mounts no volume

#### Scenario: A key that says what the plugin is

- **WHEN** a drop-in of `mise` holds `harness mine`
- **THEN** oshbx stops, names the plugin, the drop-in and the line, and says that a harness is a plugin of its own

#### Scenario: The network rules reset

- **WHEN** the drop-in directory of `mise` holds `10-reset.conf` with the line `network` alone and `20-mine.yaml`
- **THEN** the network rules of `mise` are those of `20-mine.yaml` alone

#### Scenario: The order of the drop-ins

- **WHEN** `10-a.conf` and `20-b.conf` each hold an `instruct` line
- **THEN** the line of `a` comes first

### Requirement: A drop-in can't take away what runs

`clean`, `after_push` and `check_image` alone on a line SHALL stop oshbx, which gives the plugin,
the drop-in and the line, and says to write the line to run instead:
what a plugin runs is changed by a plugin that replaces it whole.
`persist`, `cache`, `mount`, `copy`, `credential`, `instruct` and `diagnose` may be reset.

#### Scenario: A key that runs something

- **WHEN** the drop-in directory of `claude` holds `10-no-clean.conf` with the line `clean` alone
- **THEN** oshbx stops and names the plugin, the drop-in, and says to write the `clean` line to run instead

### Requirement: A sandbox drop-in

A `*.sh` of a drop-in directory SHALL follow the rule of `sandbox.sh`:
POSIX sh that defines functions `oshbx_<name>_*` and nothing that runs while it's read. oshbx SHALL send it
after the `sandbox.sh` of the plugin, in name order.
A function it defines again replaces the one before.
It SHALL check each with `sh -n` while the plugins load.

#### Scenario: A function added

- **WHEN** the drop-in directory of `mise` holds `20-extra.sh`, which defines `oshbx_mise_extra`,
  and a conf line names `mise extra`
- **THEN** `oshbx_mise_extra` runs in the sandbox

#### Scenario: A function replaced

- **WHEN** the drop-in directory of `claude` holds `30-mine.sh`, which defines `oshbx_claude_clean` again
- **THEN** that one runs in the sandbox in place of the plugin's

#### Scenario: A drop-in that doesn't parse

- **WHEN** the drop-in directory of `claude` holds `20-mine.sh` with a syntax error
- **THEN** oshbx stops before anything runs, names the plugin, the drop-in and what `sh` said,
  and says `oshbx plugins disable claude`

### Requirement: Instruction lines

`instruct TEXT...` SHALL add a line to what a harness tells its agent. oshbx SHALL gather the lines of every plugin
that is on, in load order, each under a heading with the plugin's name, into one file, `oshbx-instructions.md`,
which it writes whether or not a plugin has a line.
The text SHALL NOT hold `'''` or a control character but tab.

#### Scenario: A plugin with a line

- **WHEN** `docker-mcp` is on with its line and oshbx writes the file
- **THEN** the file contains the heading `docker-mcp`
  and under it `Save the files that an MCP tool gives you under /mnt/mcp-downloads.`

#### Scenario: No line

- **WHEN** no plugin that is on has an `instruct` line and oshbx writes the file
- **THEN** the file is there and is empty

#### Scenario: The order of the lines

- **WHEN** `opencode`, `docker-mcp` and `mine` are on, and `docker-mcp` and `mine` have a line
- **THEN** the line of `docker-mcp` comes under its heading, and the line of `mine` after it

#### Scenario: Three quotes

- **WHEN** a conf holds `instruct Use ''' there`
- **THEN** oshbx stops and prints the line

### Requirement: A host drop-in

A `*.plugin.sh` of a drop-in directory SHALL follow the rule of `plugin.sh`:
bash that defines the hooks of the plugin and does nothing else. oshbx SHALL source it
after the `plugin.sh` of the plugin, in name order, where it sources that file,
and a hook it defines again SHALL replace the one before.
It SHALL check each with `bash -n` while the plugins load.

#### Scenario: A hook added

- **WHEN** the drop-in directory of `docker-mcp` holds `30-token.plugin.sh`, which defines `docker_mcp_session_pre`
- **THEN** that hook runs before every session, after the hooks of the same name that came before it

#### Scenario: A drop-in that doesn't parse

- **WHEN** the drop-in directory of `docker-mcp` holds `30-token.plugin.sh` with a syntax error
- **THEN** oshbx stops before anything runs, names the plugin, the drop-in and what bash said,
  and says `oshbx plugins disable docker-mcp`

### Requirement: A profile drop-in

A `profile.yaml` of a drop-in directory SHALL be the profile of the plugin in place of its own. oshbx SHALL read it
whole and merge nothing: it cuts no YAML.

#### Scenario: A profile replaced

- **WHEN** the drop-in directory of `docker-mcp` holds a `profile.yaml` whose `id` is `mcp-gateway`
- **THEN** `oshbx setup` reads that file and not the `profile.yaml` of the plugin,
  and the wants say `profile mcp-gateway` and no `mcp: every tool`

#### Scenario: A profile given

- **WHEN** the plugin `mine` has no `profile.yaml` and its drop-in directory has one
- **THEN** oshbx reads it as the profile of `mine`

### Requirement: A credential file

`credential VAR PATH` SHALL say that the value of the credential VAR is in the file PATH, which oshbx reads itself.
PATH SHALL be a regular file below the home directory of the user, after the expansion and following links:
never the home directory itself, nor a file below `~/.ssh`, `~/.gnupg`, `~/.aws` or `~/.password-store`,
a configuration folder of OpenShell or of oshbx, or the folder of the state of oshbx.
Another path SHALL stop oshbx before anything runs, which prints the line.

#### Scenario: A file that gives the credential

- **WHEN** a conf has `credential A_KEY ~/.config/mine/key` and the file has one line
- **THEN** `oshbx setup` gives the provider that line for `A_KEY`, and doesn't ask a credential plugin for it

#### Scenario: A secret store

- **WHEN** a conf holds `credential A_KEY ~/.ssh/key`
- **THEN** oshbx stops before anything runs and prints the line

#### Scenario: A link to a file outside the home

- **WHEN** a conf holds `credential A_KEY ~/.config/mine/key` and that path is a link to `/etc/profile`
- **THEN** oshbx stops before anything runs and prints the line

#### Scenario: A directory

- **WHEN** a conf holds `credential A_KEY ~/.config/mine` and it is a directory
- **THEN** oshbx stops before anything runs and prints the line
