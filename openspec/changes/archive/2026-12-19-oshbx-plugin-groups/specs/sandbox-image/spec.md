# Spec Delta

## ADDED Requirements

### Requirement: The chain of layers

oshbx SHALL build the sandbox image as a chain.
The base comes first.
Then comes a layer for every plugin that is on and has an `image/` directory, in name order.
The final tag SHALL be `oshbx-sandbox`.

#### Scenario: Plugins in name order

- **WHEN** the plugins `claude` with a layer, `mise` with a layer, `opencode` with a layer and `pass` without one are on
- **THEN** the chain is base, `claude`, `mise`, `opencode`, and its result is `oshbx-sandbox`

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

## MODIFIED Requirements

### Requirement: Rebuild

`oshbx rebuild` SHALL build every stage of the chain without the layer cache, then create the sandbox.
It doesn't need a commit or a harness command.

#### Scenario: No cache

- **WHEN** `oshbx rebuild` runs
- **THEN** Docker gets `--no-cache` for every build, oshbx creates the sandbox, and no harness runs

### Requirement: Checks before the first use

After it builds the chain, oshbx SHALL run `git --version` in the final image, which has no network access.
Then it SHALL run the `image_built` hook of every plugin that defines one.
When a check fails, oshbx SHALL remove the `oshbx-sandbox` tag and stop.
The next start then builds the image again.

#### Scenario: A tool doesn't run

- **WHEN** the binary of a harness doesn't run in the new image
- **THEN** oshbx removes the tag without creating a sandbox, and the next start builds the image again

## REMOVED Requirements

### Requirement: The chain

**Reason**: Harnesses are plugins, so the chain has one list of layers in name order.
Its scenario was named for the agents-first order.

**Migration**: None.
Users have nothing to do.
The requirement `The chain of layers` replaces it.

### Requirement: A layer adds one thing

**Reason**: Its scenario was named for an agent, a word that now means the AI at work alone.

**Migration**: None.
`A layer adds a harness or a tool` replaces it.

### Requirement: Rebuild on changed inputs

**Reason**: Its scenario was named for an agent, a word that now means the AI at work alone.

**Migration**: None.
Users have nothing to do.
The requirement `Rebuild on a changed input` replaces it.
