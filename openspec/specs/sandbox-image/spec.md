# sandbox-image Specification

## Purpose

The image a sandbox runs from: a base, one layer per agent that is on, one per plugin that brings a tool,
and how oshbx builds that chain, checks it and knows when to build it again.

## Requirements

### Requirement: The chain

The sandbox image SHALL be built as a chain: the base, then a layer for every agent that is on, in name order,
then a layer for every plugin that is on and has an `image/` directory, in name order.
The final image SHALL be tagged `oshbx-sandbox`.

#### Scenario: Agents then plugins

- **WHEN** the agents `claude` and `opencode`, and the plugins `mise` with a layer and `pass` without one, are on
- **THEN** the chain is base, `claude`, `opencode`, `mise`, and its result is `oshbx-sandbox`

### Requirement: Form of a layer

Every layer's `Dockerfile` SHALL start with `ARG BASE` and then `FROM ${BASE}`. oshbx SHALL build the base first
and pass the tag of each stage to the next as `BASE`.

#### Scenario: The tag is passed on

- **WHEN** the chain is built
- **THEN** each layer's build receives the tag of the stage before it as `BASE`

### Requirement: What a base holds

A base SHALL hold only what oshbx and OpenShell need: `bash`, `git` and `ca-certificates`,
a passwd entry for uid 1000 whose shell is `/bin/bash`, `HOME=/sandbox` and `DO_NOT_TRACK=1`, a numeric `USER`,
the `/sandbox` skeleton (`.config`, `.cache`, `.local/share`, `.local/state`) and `/etc/profile.d/oshbx.sh`.
Its `git` SHALL know both object formats of git, SHA-1 and SHA-256.

#### Scenario: A new sandbox

- **WHEN** a command runs in a sandbox made from a base alone
- **THEN** `bash` and `git` run with no network, `$HOME` is `/sandbox`, and `DO_NOT_TRACK` is `1`

### Requirement: The XDG variables stay unset in a sandbox

A base SHALL leave the XDG variables unset.
The persisted folders are mounted at the XDG defaults under `/sandbox`,
so that a tool in the sandbox finds them without a variable.

#### Scenario: A tool looks for its state

- **WHEN** a tool in the sandbox asks for `$XDG_STATE_HOME`
- **THEN** it is unset, and the tool falls back to `/sandbox/.local/state`

### Requirement: Pinned variables

A variable that a base or a layer sets with `ENV` SHALL also be held `readonly` by a file of it under `/etc/profile.d`,
which belongs to root.
A login shell reads that file before the profile of the home, and there the variable keeps its value.

#### Scenario: A profile tries to override

- **WHEN** a login shell starts and a profile of the home assigns the variable
- **THEN** the assignment fails and the variable keeps its value

### Requirement: The base

oshbx SHALL ship one base, `alpine`, and SHALL build on it when `config` names no base.
`base=` in `config` SHALL resolve from `${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/bases/` first
and fall back to the repository's bundled `bases/`.

#### Scenario: The default

- **WHEN** `config` names no base
- **THEN** the sandbox image is built on `alpine`

#### Scenario: Another base

- **WHEN** `config` holds `base=` with the name of another base in `bases/`
- **THEN** the sandbox image is built on that base

### Requirement: A base that is not there

A name in `base=` with no directory in `bases/` SHALL stop oshbx with a remedy that names the bases that are there.

#### Scenario: A misspelt base

- **WHEN** `config` holds `base=alpin`
- **THEN** oshbx stops and names `alpine`

### Requirement: Pinned by digest

Every image a base or a layer refers to, in `FROM` and in `COPY --from` alike, SHALL be pinned by digest.

#### Scenario: The lint checks it

- **WHEN** a layer names an image without a digest
- **THEN** the lint of the repository fails

### Requirement: A layer adds one thing

A layer SHALL add one thing: an agent, with its configuration under `/etc` and owned by root,
since the agent can replace any file in its HOME; or the tool of a plugin.

#### Scenario: The configuration of an agent

- **WHEN** an agent's layer is built
- **THEN** its configuration is under `/etc/<agent>` and owned by root

### Requirement: A layer builds on every base

A layer SHALL build on every base oshbx ships.
It copies a pinned binary from an upstream image, or it branches on the package manager.
A layer that cannot support a base SHALL fail the build with a message that names the base.

#### Scenario: A binary for one libc

- **WHEN** the binary of a layer does not exist for the libc of the selected base
- **THEN** the build fails and the message names the base

### Requirement: The inputs of an image

oshbx SHALL label the final image `oshbx.inputs` with a hash of the files of the base and of every layer,
in the order of the chain.

#### Scenario: The label

- **WHEN** the chain is built
- **THEN** `oshbx-sandbox` carries the label `oshbx.inputs` with that hash

### Requirement: Built again when the inputs change

When the label of `oshbx-sandbox` differs from the hash oshbx computes, oshbx SHALL build the chain again,
and the sandbox SHALL be replaced at its next start, after its pull.

#### Scenario: A file of a layer changed

- **WHEN** a file in the `image/` directory of a layer changed since the image was built
- **THEN** the next start builds the chain again

#### Scenario: An agent turned on

- **WHEN** an agent with a layer is turned on
- **THEN** the hash changes, the image is built again, and the sandbox is replaced at its next start

### Requirement: The base is built by its own hash

The base SHALL be tagged `oshbx-base:<hash of its files>` and built again only when that hash changes.

#### Scenario: An unchanged base

- **WHEN** the chain is built twice and no file of the base changed
- **THEN** the base is built once

### Requirement: Temporary tags are removed

The stages between the base and the final image SHALL carry temporary tags, which oshbx removes once the chain is built.

#### Scenario: After the build

- **WHEN** the chain is built
- **THEN** no tag remains but the base's and `oshbx-sandbox`

### Requirement: The files of a layer are staged following links

oshbx SHALL copy the files of a base or a layer into a staging directory before the build, following links.
A link whose target is gone SHALL be left out, and the build SHALL go on.

#### Scenario: A dangling link

- **WHEN** the `image/` directory of a layer holds a link whose target does not exist
- **THEN** the build goes on without what it points to

### Requirement: Rebuild

`oshbx rebuild` SHALL build every stage of the chain without the layer cache, then create the sandbox.
It SHALL run no agent and need no commit.

#### Scenario: No cache

- **WHEN** `oshbx rebuild` runs
- **THEN** every build is made with `--no-cache`, the sandbox is created, and no agent command runs

### Requirement: The image is checked before it is used

After the chain is built, oshbx SHALL run `git --version` in the final image with no network,
then the `image_built` hook of every agent and plugin that defines one.
A check that fails SHALL remove the `oshbx-sandbox` tag and stop oshbx, so that the next start builds the image again.
From the first build of a chain on, whatever the tag holds counts as unchecked: oshbx ended before the checks passed,
by an interrupt from the keyboard included, SHALL leave no such image under it.

#### Scenario: A tool does not run

- **WHEN** the binary of an agent does not run in the new image
- **THEN** the tag is removed, no sandbox is created, and the next start builds the image again

#### Scenario: A signal during the build

- **WHEN** a signal meant for oshbx alone ends it while the final image is being built
- **THEN** the build is ended with it, no unchecked image keeps the `oshbx-sandbox` tag,
  and the next start builds the image again

### Requirement: The user of the image

oshbx SHALL read the `USER` of the final image.
When it is not a numeric uid, with an optional gid, oshbx SHALL stop and name the remedy:
set `USER` to a number in the base or in the last layer.

#### Scenario: A name

- **WHEN** the `USER` of the final image is `opencode`
- **THEN** oshbx stops and names the remedy

#### Scenario: A number

- **WHEN** the `USER` of the final image is `1000`
- **THEN** oshbx goes on and uses 1000 as the owner of the volumes it creates

### Requirement: Clear failures before anything is built

A missing base, a directory with an `image/` directory but no `Dockerfile`,
or files of a layer that cannot be read SHALL stop oshbx with a remedy, before anything is built.

#### Scenario: No Dockerfile

- **WHEN** a plugin has an `image/` directory without a `Dockerfile`
- **THEN** oshbx stops and names the missing file

### Requirement: An image that does not build

When a build fails, oshbx SHALL stop with the output of Docker and SHALL NOT create a sandbox.

#### Scenario: The build fails

- **WHEN** Docker fails to build a stage
- **THEN** oshbx stops, the output of Docker is shown, and no sandbox is created

### Requirement: Superseded images are removed

When a command that built the chain or checked that it is current ends, and when `oshbx prune` runs,
oshbx SHALL remove every tag of `oshbx-base` but the one with the base's current hash,
and every image without a tag that carries the label `oshbx.inputs`, which are the final images of former chains.

#### Scenario: After a build

- **WHEN** a command built a new final image and replaced the sandbox that ran from the previous one
- **THEN** the previous final image is removed when the command ends, the base's tag stays,
  and the command prints nothing about it

#### Scenario: The base changed

- **WHEN** a file of the base changed and the chain was built again
- **THEN** the tag of the former base is removed when the command ends

#### Scenario: oshbx prune

- **WHEN** `oshbx prune` runs and the tag of a former base or the final image of a former chain is there
- **THEN** they are removed, and oshbx names each of them

### Requirement: An image a sandbox still runs from stays

oshbx SHALL leave an image that a sandbox still runs from, and SHALL remove it once that sandbox is gone.

#### Scenario: A sandbox still runs from it

- **WHEN** a command ends while a sandbox still runs from the previous final image
- **THEN** that image stays, and `oshbx prune` removes it once that sandbox is gone

### Requirement: No image is removed with a prebuilt source

With `from=` or `template=` in `config`, oshbx SHALL remove no image.

#### Scenario: A prebuilt source

- **WHEN** `config` holds `from=` or `template=` and `oshbx prune` runs
- **THEN** no image is removed
