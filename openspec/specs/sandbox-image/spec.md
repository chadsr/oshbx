# sandbox-image Specification

## Purpose

The image a sandbox runs from has a base, one layer per agent that is on and one per plugin that brings a tool.
This spec says how oshbx builds that chain and when it builds it again.

## Requirements

### Requirement: The chain

oshbx SHALL build the sandbox image as a chain.
The base comes first.
Then comes a layer for every agent that is on, in name order,
and then a layer for every plugin that is on and has an `image/` directory, in name order.
The final tag SHALL be `oshbx-sandbox`.

#### Scenario: Agents then plugins

- **WHEN** the agents `claude` and `opencode`, and the plugins `mise` with a layer and `pass` without one, are on
- **THEN** the chain is base, `claude`, `opencode`, `mise`, and its result is `oshbx-sandbox`

### Requirement: Form of a layer

Every layer's `Dockerfile` SHALL start with `ARG BASE` and then `FROM ${BASE}`. oshbx SHALL build the base first
and pass the tag of each stage to the next as `BASE`.

#### Scenario: The next stage gets the tag

- **WHEN** oshbx builds the chain
- **THEN** each layer's build receives the tag of the stage before it as `BASE`

### Requirement: Contents of a base

A base SHALL contain what oshbx and OpenShell need and nothing more.
That is `bash`, `git` and `ca-certificates`.
The rest is a passwd entry for uid 1000 whose shell is `/bin/bash`, and a numeric `USER`.
The environment of a base has `HOME=/sandbox` and `DO_NOT_TRACK=1`.
`/sandbox` has the skeleton (`.config`, `.cache`, `.local/share` and `.local/state`),
and `/etc/profile.d/oshbx.sh` is there.
Its `git` SHALL know both object formats of git, SHA-1 and SHA-256.

#### Scenario: A new sandbox

- **WHEN** a command runs in a sandbox made from a base alone
- **THEN** `bash` and `git` have no network access, `$HOME` is `/sandbox` and `DO_NOT_TRACK` is `1`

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

#### Scenario: The default

- **WHEN** `config` has no `base=` line
- **THEN** oshbx builds the sandbox image on `alpine`

#### Scenario: Another base

- **WHEN** `config` holds `base=` with the name of another base in `bases/`
- **THEN** oshbx builds the sandbox image on that base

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

### Requirement: A layer adds one thing

A layer SHALL add one thing: an agent or the tool of a plugin.
The configuration of an agent goes under `/etc` and belongs to root, since the agent can replace any file in its HOME.

#### Scenario: The configuration of an agent

- **WHEN** oshbx builds an agent's layer
- **THEN** its configuration is under `/etc/<agent>` and belongs to root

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
- **THEN** `tests/image.sh` fails and names the image

### Requirement: The inputs of an image

oshbx SHALL label the final image `oshbx.inputs` with a hash of the files of the base and of every layer,
in the order of the chain.

#### Scenario: The label

- **WHEN** oshbx builds the chain
- **THEN** `oshbx-sandbox` has the label `oshbx.inputs` with that hash

### Requirement: Rebuild on changed inputs

When the label of `oshbx-sandbox` differs from the hash oshbx computes, oshbx SHALL build the chain again.
The next start of the sandbox then replaces it, after its pull.

#### Scenario: A file of a layer changed

- **WHEN** a file in the `image/` directory of a layer changed since oshbx built the image
- **THEN** the next start builds the chain again

#### Scenario: An agent turned on

- **WHEN** a user turns on an agent with a layer
- **THEN** the hash changes, oshbx builds the image again, and the next start replaces the sandbox

### Requirement: A separate hash for the base

The base SHALL have the tag `oshbx-base:<hash of its files>`,
and oshbx SHALL build it again when that hash changes and at no other time.

#### Scenario: An unchanged base

- **WHEN** oshbx builds the chain twice and no file of the base changed
- **THEN** oshbx builds the base once

### Requirement: Removal of temporary tags

The stages between the base and the final image SHALL have temporary tags,
and oshbx removes them when oshbx has built the chain.

#### Scenario: After the build

- **WHEN** oshbx builds the chain
- **THEN** no tag remains but the base's and `oshbx-sandbox`

### Requirement: Staging follows links

oshbx SHALL copy the files of a base or a layer into a staging directory before the build,
following links. oshbx SHALL skip a link whose target doesn't exist, and the build SHALL go on.

#### Scenario: A dangling link

- **WHEN** the `image/` directory of a layer contains a link whose target doesn't exist
- **THEN** the build goes on without what it points to

### Requirement: Rebuild

`oshbx rebuild` SHALL build every stage of the chain without the layer cache, then create the sandbox.
It doesn't need a commit or an agent command.

#### Scenario: No cache

- **WHEN** `oshbx rebuild` runs
- **THEN** Docker gets `--no-cache` for every build, oshbx creates the sandbox, and no agent command runs

### Requirement: Checks before the first use

After it builds the chain, oshbx SHALL run `git --version` in the final image, which has no network access,
and then the `image_built` hook of every agent and plugin that defines one.
When a check fails, oshbx SHALL remove the `oshbx-sandbox` tag and stop.
The next start then builds the image again.

#### Scenario: A tool doesn't run

- **WHEN** the binary of an agent doesn't run in the new image
- **THEN** oshbx removes the tag without creating a sandbox, and the next start builds the image again

### Requirement: No unchecked image under the tag

From the first build of a chain on, oshbx SHALL count whatever is under the tag as unchecked until the checks pass.
An interrupt from the keyboard that ends oshbx before that counts too,
and oshbx SHALL NOT leave such an image under the tag.

#### Scenario: A signal during the build

- **WHEN** a signal meant for oshbx alone ends it while oshbx builds the final image
- **THEN** the build ends with it and no unchecked image keeps the `oshbx-sandbox` tag.
  The next start builds the image again

### Requirement: The user of the image

oshbx SHALL read the `USER` of the final image.
When it's not a numeric uid, with an optional gid, oshbx SHALL stop and give the remedy:
set `USER` to a number in the base or in the last layer.

#### Scenario: A name

- **WHEN** the `USER` of the final image is `opencode`
- **THEN** oshbx stops and gives the remedy

#### Scenario: A number

- **WHEN** the `USER` of the final image is `1000`
- **THEN** oshbx goes on and uses 1000 as the owner of the volumes it creates

### Requirement: Checks before the first build

A missing base, a directory with an `image/` directory but no `Dockerfile`,
or files of a layer that oshbx can't read SHALL stop oshbx with a remedy before the first build.

#### Scenario: No Dockerfile

- **WHEN** a plugin has an `image/` directory without a `Dockerfile`
- **THEN** oshbx stops and prints the missing path

### Requirement: An image that doesn't build

When a build fails, oshbx SHALL stop with the output of Docker and SHALL NOT create a sandbox.

#### Scenario: The build fails

- **WHEN** Docker fails to build a stage
- **THEN** oshbx stops, prints the output of Docker and doesn't create a sandbox

### Requirement: Removal of superseded images

When a command that built the chain or checked that it's current ends, and when `oshbx prune` runs,
oshbx SHALL remove every tag of `oshbx-base` but the one with the base's current hash,
and every untagged image with the label `oshbx.inputs`, the final images of former chains.

#### Scenario: After a build

- **WHEN** a command built a new final image and replaced the sandbox that ran from the previous one
- **THEN** oshbx removes the previous final image when the command ends, the base's tag stays,
  and the command prints nothing about it

#### Scenario: The base changed

- **WHEN** a file of the base changed and oshbx built the chain again
- **THEN** oshbx removes the tag of the former base when the command ends

#### Scenario: oshbx prune

- **WHEN** `oshbx prune` runs and the tag of a former base or the final image of a former chain is there
- **THEN** oshbx removes them and prints each one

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
