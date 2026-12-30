# Spec Delta

## ADDED Requirements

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

## MODIFIED Requirements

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

### Requirement: Staging follows links

oshbx SHALL copy the files of a base or a layer into a directory of its own under one staging directory
before the build, following links. oshbx SHALL skip a link whose target doesn't exist, and the build SHALL go on.

#### Scenario: A dangling link

- **WHEN** the `image/` directory of a layer contains a link whose target doesn't exist
- **THEN** the build goes on without what it points to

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

## REMOVED Requirements

### Requirement: Form of a layer

**Reason**: oshbx passes no tag of a stage to the next.
The `Dockerfile` of a layer keeps its form, and the chain is one build, as `One build for the chain` says.

**Migration**: Nothing to do.
A layer keeps `ARG BASE` and `FROM ${BASE}`.

### Requirement: A separate hash for the base

**Reason**: The base is the first stage of the one build and has no tag.
The build cache of the driver builds the stage again when its files change and serves it otherwise.

**Migration**: Nothing to do.
Tags `oshbx-base:<hash>` that an older oshbx left go by hand once.

### Requirement: Removal of temporary tags

**Reason**: No stage between the base and the final image has a tag.
The chain is one build, and its result alone is tagged.

**Migration**: Nothing to do.
