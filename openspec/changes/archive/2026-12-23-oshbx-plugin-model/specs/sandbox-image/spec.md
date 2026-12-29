# Spec Delta

## ADDED Requirements

### Requirement: The instructions file of a layer

Before it builds the layer of a harness, oshbx SHALL write `oshbx-instructions.md` into its staging directory,
made of the `instruct` lines of every plugin that is on, as `plugin-api` says.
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

## MODIFIED Requirements

### Requirement: The chain of layers

oshbx SHALL build the sandbox image as a chain.
The base comes first.
Then comes a layer for every plugin that is on and has an `image/` directory, in load order, as `plugin-api` says.
The final tag SHALL be `oshbx-sandbox`.

#### Scenario: Plugins in name order

- **WHEN** the plugins `claude` with a layer, `mise` with a layer, `opencode` with a layer and `pass` without one are on
- **THEN** the chain is base, `claude`, `mise`, `opencode`, and its result is `oshbx-sandbox`

### Requirement: Checks before the first use

After it builds the chain, oshbx SHALL run `git --version` in the final image, which has no network access.
It SHALL then run the `image_built` hook of every plugin that defines one, and then the `check_image` line of each conf.
When a check fails, oshbx SHALL remove the `oshbx-sandbox` tag and stop.
The next start then builds the image again.

#### Scenario: A tool doesn't run

- **WHEN** the binary of a harness doesn't run in the new image
- **THEN** oshbx removes the tag without creating a sandbox, and the next start builds the image again

#### Scenario: The check of a conf

- **WHEN** the conf of a plugin has `check_image` and its command doesn't run in the new image
- **THEN** oshbx removes the tag without creating a sandbox, and the next start builds the image again
