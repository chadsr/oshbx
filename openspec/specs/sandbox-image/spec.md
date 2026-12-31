# sandbox-image Specification

## Purpose

The image a sandbox runs from has a base and one layer per plugin that brings a tool.
This spec says how oshbx builds that chain and when it builds it again.

## Requirements

### Requirement: Contents of a base

A base SHALL contain what oshbx, OpenShell and agents need and nothing more.
That is `bash`, `git`, `ca-certificates`, the GNU `coreutils`, `findutils`, `grep`, `sed`,
`gawk` and `diffutils` in place of the BusyBox applets, and `make`, `curl`, `jq`, `ripgrep` and `zstd`.
The rest is a passwd entry for uid 1000 whose shell is `/bin/bash`, and a numeric `USER`.
The environment of a base has `HOME=/sandbox` and `DO_NOT_TRACK=1`.
`/sandbox` has the skeleton, and `/etc/profile.d/oshbx.sh` is there.

#### Scenario: A new sandbox

- **WHEN** a command runs in a sandbox made from a base alone
- **THEN** `bash` and `git` have no network access, `$HOME` is `/sandbox`, `DO_NOT_TRACK` is `1`,
  `/sandbox` has `.config`, `.cache`, `.local/share` and `.local/state`, `zstd` is on the `PATH`,
  and `git` knows both object formats of git, SHA-1 and SHA-256

#### Scenario: A command of an agent

- **WHEN** a command runs in a sandbox made from a base alone
- **THEN** `grep -P`, `date -d yesterday` and `sed -n '0,/x/p'` give the answer of GNU and not of BusyBox,
  an `awk` with an array in an array runs, and `make`, `curl`, `jq` and the `rg` of `ripgrep` are on the `PATH`

### Requirement: Unset XDG variables in a sandbox

A base SHALL leave the XDG variables unset. oshbx mounts the persisted folders at the XDG defaults under `/sandbox`,
so that a tool in the sandbox finds them without a variable.

#### Scenario: A tool looks for its state

- **WHEN** a tool in the sandbox reads `$XDG_STATE_HOME`
- **THEN** it's unset, and the tool falls back to `/sandbox/.local/state`

### Requirement: Pinned variables

A variable that a base or a layer sets with `ENV` SHALL also come from a file under `/etc/profile.d`
that marks it `readonly` and belongs to root.
A login shell reads that file before the profile of the home, and there the variable keeps its value.

#### Scenario: A profile tries to override

- **WHEN** a login shell starts and a profile of the home assigns the variable
- **THEN** the assignment fails and the variable keeps its value

### Requirement: The base

oshbx SHALL bundle one base, `alpine`, and SHALL build on it when `config` has no `base=` line.
`base=` in `config` SHALL resolve from `${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/bases/` first
and fall back to the repository's bundled `bases/`.
A base in the `bases/` of the configuration folder SHALL be built only when `base=` names it.

#### Scenario: The default

- **WHEN** `config` has no `base=` line
- **THEN** oshbx builds the sandbox image on `alpine`

#### Scenario: A directory of the default base

- **WHEN** `config` has no `base=` line and the `bases/` of the configuration folder holds `alpine`
- **THEN** oshbx builds the sandbox image on the bundled `alpine`, and nothing of that directory is in the image

#### Scenario: Another base

- **WHEN** `config` holds `base=` with the name of another base in `bases/`
- **THEN** oshbx builds the sandbox image on that base

#### Scenario: The base that `base=` names

- **WHEN** `config` holds `base=alpine` and the `bases/` of the configuration folder holds `alpine`
- **THEN** oshbx builds the sandbox image on that `alpine`

#### Scenario: A link whose target is gone

- **WHEN** `config` holds `base=alpine`
  and `bases/alpine` of the configuration folder is a link whose target doesn't exist
- **THEN** oshbx stops and names the link and its target

### Requirement: A base that is not there

A name in `base=` with no directory in `bases/` SHALL stop oshbx with a remedy that gives the bases that exist.

#### Scenario: A misspelt base

- **WHEN** `config` holds `base=alpin`
- **THEN** oshbx stops and names `alpine`

### Requirement: Pinned by digest

A base or a layer SHALL pin every image it refers to by digest, in `FROM` and in `COPY --from` alike.

#### Scenario: An image without a digest

- **WHEN** a `FROM` or a `COPY --from` of a base or a layer has no digest
- **THEN** Renovate proposes its digest

### Requirement: A layer builds on every base

A layer SHALL build on every base that oshbx bundles, on x86_64 and on aarch64.
It copies a pinned binary from an upstream image, or it branches on the package manager or on the architecture.
A layer that can't support a base or an architecture SHALL fail the build with a message that gives the base.

#### Scenario: A binary for one libc

- **WHEN** the binary of a layer doesn't exist for the libc of the selected base
- **THEN** the build fails and the message gives the base

#### Scenario: A build on aarch64

- **WHEN** oshbx builds the chain on an aarch64 host, such as an Apple Silicon Mac
- **THEN** every bundled layer builds, and the binary of each runs in the result

#### Scenario: An image of one architecture

- **WHEN** a layer copies from an image pinned by a digest that has no aarch64
- **THEN** `make test-image` fails before a build, and the message gives the image

### Requirement: The inputs of an image

oshbx SHALL label the final image `oshbx.inputs` with a hash of the files of the base and of every layer,
in the order of the chain.

#### Scenario: The label

- **WHEN** oshbx builds the chain
- **THEN** `oshbx-sandbox` has the label `oshbx.inputs` with that hash

### Requirement: Staging follows links

oshbx SHALL copy the files of a base or a layer into a directory of its own under one staging directory
before the build, following links. oshbx SHALL skip a link whose target doesn't exist, and the build SHALL go on.

#### Scenario: A dangling link

- **WHEN** the `image/` directory of a layer contains a link whose target doesn't exist
- **THEN** the build goes on without what it points to

### Requirement: Rebuild

`oshbx rebuild` SHALL build the chain without the layer cache, then create the sandbox.
It doesn't need a commit or a harness command.

#### Scenario: No cache

- **WHEN** `oshbx rebuild` runs
- **THEN** the driver's one build gets `--no-cache`, oshbx creates the sandbox, and no harness runs

### Requirement: Checks before the first use

After it builds the chain, oshbx SHALL run `git --version` in the final image, which has no network.
It SHALL run the `check_image` line of each conf in the same call, each with the version flag.
Then it SHALL run the `image_built` hook of every plugin that defines one.
When a check fails, oshbx SHALL remove the `oshbx-sandbox` tag and stop.
The next start then builds the image again.

#### Scenario: One run

- **WHEN** the plugins `mise` and `npm` are on, with `check_image mise` and `check_image npm`
- **THEN** one call runs in the final image, and in it `git --version`, `mise --version` and `npm --version` run,
  before any `image_built` hook

#### Scenario: A tool doesn't run

- **WHEN** the binary of a harness doesn't run in the new image
- **THEN** oshbx removes the tag without creating a sandbox, and the next start builds the image again

#### Scenario: The check of a conf

- **WHEN** the conf of a plugin has `check_image` and its command doesn't run in the new image
- **THEN** oshbx removes the tag without creating a sandbox, and the next start builds the image again

### Requirement: No unchecked image under the tag

From the first build of a chain on, oshbx SHALL count whatever is under the tag as unchecked until the checks pass.
An interrupt from the keyboard that ends oshbx before that counts too,
and oshbx SHALL NOT leave such an image under the tag.

#### Scenario: A signal during the build

- **WHEN** a signal meant for oshbx alone ends it while oshbx builds the final image
- **THEN** the build ends with it and no unchecked image keeps the `oshbx-sandbox` tag.
  The next start builds the image again

### Requirement: Checks before the first build

A missing base, a directory with an `image/` directory but no `Dockerfile`,
or files of a layer that oshbx can't read SHALL stop oshbx.
A `Dockerfile` that oshbx can't write into the one `Dockerfile` SHALL stop it too.
The stop comes with a remedy, before the first build.

#### Scenario: No Dockerfile

- **WHEN** a plugin has an `image/` directory without a `Dockerfile`
- **THEN** oshbx stops and prints the missing path

#### Scenario: A Dockerfile oshbx can't combine

- **WHEN** a layer's `Dockerfile` holds `ADD`, a `COPY` in JSON form, `${BASE}` outside its `FROM ${BASE}` line,
  or no `FROM ${BASE}` line
- **THEN** oshbx stops before the build.
  The message gives the `Dockerfile`, the line and what to write instead

### Requirement: An image that doesn't build

When a build fails, oshbx SHALL stop with the output of Docker and SHALL NOT create a sandbox.

#### Scenario: The build fails

- **WHEN** Docker fails to build a stage
- **THEN** oshbx stops, prints the output of Docker and doesn't create a sandbox

### Requirement: Removal of superseded images

When a command that built the chain or checked that it's current ends, and when `oshbx prune` runs,
oshbx SHALL remove old images.
That is every untagged image with the label `oshbx.inputs`, the final images of former chains.

#### Scenario: After a build

- **WHEN** a command built a new final image and replaced the sandbox that ran from the previous one
- **THEN** oshbx removes the previous final image when the command ends, and the command prints nothing about it

#### Scenario: The base changed

- **WHEN** a file of the base changed and oshbx built the chain again
- **THEN** the command ends without removing anything for the base, which has no tag, and prints nothing about it

#### Scenario: oshbx prune

- **WHEN** `oshbx prune` runs and the final image of a former chain is there
- **THEN** oshbx removes it and prints it

### Requirement: An image a sandbox still runs from stays

oshbx SHALL leave an image that a sandbox still runs from, and SHALL remove it once that sandbox no longer exists.

#### Scenario: A sandbox still runs from it

- **WHEN** a command ends while a sandbox still runs from the previous final image
- **THEN** that image stays, and `oshbx prune` removes it once that sandbox no longer exists

### Requirement: Prebuilt sources keep their images

With `from=` or `template=` in `config`, oshbx SHALL leave every image alone.

#### Scenario: A prebuilt source

- **WHEN** `config` holds `from=` or `template=` and `oshbx prune` runs
- **THEN** the images stay as they are

### Requirement: The chain of layers

oshbx SHALL build the sandbox image as a chain.
The base comes first.
Then a layer for the drop-in directory of the base when it holds an `image/` directory.
Then, for every plugin that is on and has an `image/` directory, in load order, as `plugin-api` says, its layer.
Right after it comes a layer for the drop-in directory of that plugin when it holds an `image/` directory.
The final tag SHALL be `oshbx-sandbox`.

#### Scenario: Plugins in name order

- **WHEN** the plugins `claude` with a layer, `mise` with a layer, `opencode` with a layer and `pass` without one are on
- **THEN** the chain is base, `claude`, `mise`, `opencode`, and its result is `oshbx-sandbox`

#### Scenario: A layer of the base's drop-ins

- **WHEN** `bases/alpine.d` holds `image/Dockerfile`,
  and the plugins `claude` with a layer and `pass` without one are on
- **THEN** the chain is base, the layer of `alpine.d`, `claude`

#### Scenario: A layer of a plugin's drop-ins

- **WHEN** the drop-in directory of `claude` holds `image/Dockerfile` and the plugin `mise` has a layer
- **THEN** the chain is base, `claude`, the layer of its drop-in directory, `mise`

### Requirement: A layer adds a harness or a tool

A layer SHALL add one thing: a harness or the tool of a plugin.
The configuration of a harness goes under `/etc` and belongs to root, since the agent can replace any file in its HOME.

#### Scenario: The configuration of a harness

- **WHEN** oshbx builds the layer of a harness
- **THEN** its configuration is under `/etc/<harness>` and belongs to root

### Requirement: Rebuild on a changed input

When the label of `oshbx-sandbox` differs from the hash oshbx computes, oshbx SHALL build the chain again.
The next start of the sandbox then replaces it, after its pull.

#### Scenario: A file of a layer changed

- **WHEN** a file in the `image/` directory of a layer changed since oshbx built the image
- **THEN** the next start builds the chain again

#### Scenario: A plugin turned on

- **WHEN** a user turns on a plugin with a layer
- **THEN** the hash changes, oshbx builds the image again, and the next start replaces the sandbox

### Requirement: The instructions file of a layer

Before it builds the layer of a harness,
oshbx SHALL write `oshbx-instructions.md` into the directory of that layer under the staging directory.
The file is made of the `instruct` lines of every plugin that is on, as `plugin-api` says.
The file SHALL be among the files the label `oshbx.inputs` hashes.
When plugins that are on have `instruct` lines and no layer of a harness is built, oshbx SHALL warn once.
The warning gives what skips the layer, where such lines go on the host, and the drop-in that would end them.

#### Scenario: A line changed

- **WHEN** a plugin that is on gains an `instruct` line and a session starts
- **THEN** oshbx builds a new image and replaces the sandbox

#### Scenario: Without a harness layer

- **WHEN** the harness that is on brings no `image/`
- **THEN** no file is written and no build fails

#### Scenario: Lines that reach no agent

- **WHEN** a plugin that is on has an `instruct` line and `config` sets `from=`, with `opencode` on
- **THEN** oshbx warns once that no agent gets the line, naming `from=`,
  `/home/me/.config/opencode/AGENTS.md` and `docker-mcp.d/10-no-instruct.conf` with `instruct` alone
  as the way to end the lines, and the session starts

### Requirement: A drop-in directory of the base

The `bases/` of the configuration folder MAY hold `<base>.d/`, the drop-in directory of the base that `base=` names.
It is that of `alpine` when `config` has no `base=` line.
It MAY hold an `image/` directory with a `Dockerfile`, and `*.yaml` files with network rules.
It SHALL be no base: the bases oshbx names SHALL leave it out.
A drop-in directory whose name is no base SHALL make oshbx warn once.
The warning gives the directory and the fix: rename it to `<base>.d` or remove it.

#### Scenario: Left out of the bases

- **WHEN** `config` holds `base=alpin` and the `bases/` of the configuration folder holds `alpine.d`
- **THEN** the remedy names `alpine` alone

#### Scenario: A name that is no base

- **WHEN** the `bases/` of the configuration folder holds `debuan.d` with a file
- **THEN** oshbx warns once that `debuan.d` is not the drop-in directory of a base, and says to rename it or remove it

#### Scenario: No Dockerfile

- **WHEN** `bases/alpine.d` holds an `image/` directory without a `Dockerfile`
- **THEN** oshbx stops before anything runs, names the directory and says to add one or remove the directory

#### Scenario: A file changed

- **WHEN** a file of the layer of `alpine.d` changed since oshbx built the image
- **THEN** the next start builds the chain again

### Requirement: The drop-ins of the base that are no drop-ins

The drop-in directory of the base SHALL hold `*.yaml` files and an `image/` directory alone.
Any other entry in it SHALL stop oshbx before anything runs. oshbx SHALL name the entry
and say what a drop-in of the base is.

#### Scenario: A file that is no drop-in

- **WHEN** `bases/alpine.d` holds a `README.md`, or a file that ends in `.yml`
- **THEN** oshbx stops before anything runs with an `ERROR` line that gives the file and its fix:
  rename it to end in `.yaml`, or remove it

#### Scenario: A directory that ends in .yaml

- **WHEN** `bases/alpine.d/x.yaml` is a directory
- **THEN** oshbx stops before anything runs with an `ERROR` line that gives the directory, and no shell error

### Requirement: One build for the chain

Every layer's `Dockerfile` SHALL start with `ARG BASE` and then `FROM ${BASE}`. oshbx SHALL build the chain
as one build.
It SHALL write one `Dockerfile` with a stage per stage of the chain, in the order of the chain.
The base comes first.
In each layer after it, the stage before it takes the place of `FROM ${BASE}`.
It SHALL run one build of the driver with the staging directory as its context.
Its result SHALL have the tag `oshbx-sandbox`.

#### Scenario: One build

- **WHEN** oshbx builds the chain
- **THEN** the driver builds once.
  The `Dockerfile` it builds has the stages of the chain in its order, each after the base on the one before it

#### Scenario: A layer that names its stage

- **WHEN** a layer's `Dockerfile` holds `FROM ${BASE} AS final`
- **THEN** the stage of the layer in the one `Dockerfile` is the one that line names

### Requirement: A layer keeps its own stages and files

In the one `Dockerfile` of the chain,
oshbx SHALL rename the other stages of a layer and what in the layer refers to them.
It SHALL prefix the sources of the `COPY` lines of the layer with the directory of the layer in the staging directory.
Two layers MAY give a stage the same name, and MAY copy a file of the same name.

#### Scenario: Two layers with a `package` stage

- **WHEN** two layers of the chain each hold `FROM node AS package` and `COPY --from=package /out /out`
- **THEN** each copies from its own stage, and the build of the chain succeeds

#### Scenario: Two layers with a `profile.sh`

- **WHEN** two layers of the chain each hold `COPY profile.sh /etc/profile.d/<name>.sh`, each with its own file
- **THEN** the image has the `profile.sh` of each layer under the path of its line
