# Spec Delta

## ADDED Requirements

### Requirement: The tools of a repository are a cache

The mise plugin SHALL hold `cache /sandbox/.local/share/mise/installs` in its `plugin.conf`,
which is where mise puts the tools it installs.
A sandbox it replaces SHALL start with the tools in the cache when the platform is the same,
and install them again otherwise.
Its README SHALL say so, and say where the archive is, how big it gets and which file to remove to drop it.

#### Scenario: A replacement sandbox

- **WHEN** a session installed the tools of a repository and oshbx replaces the sandbox on the same platform
- **THEN** the new sandbox starts with the tools, and the push runs `mise install` to add what's missing

#### Scenario: The README

- **WHEN** someone reads the README of the mise plugin
- **THEN** it says that the tools come back on the same platform and are installed again on another one.
  It also says where the archive is, how big it gets and which file to remove

### Requirement: The network rules of mise

The README of `mise` SHALL say that a `*.yaml` file of `mise.d/` adds rules after those of its own `network.yaml`,
as `sandbox-policy` says.
It SHALL also say that the line `network` alone in a `*.conf` drop-in of that directory drops the rules of its own file.
It SHALL show how to change one: `mise.d/10-reset.conf` with `network` alone,
and `mise.d/20-mine.yaml` holding the entries of the plugin's own file, which start with `mise_`.

#### Scenario: The page says so

- **WHEN** someone reads the README of the mise plugin
- **THEN** it names `mise.d/`, says that a `*.yaml` file there adds rules and
  that `network` alone drops the rules of its own file.
  It also shows `10-reset.conf` with `20-mine.yaml` holding the entries that start with `mise_`

### Requirement: The instruction of docker-mcp

The `plugin.conf` of the `docker-mcp` plugin SHALL hold two `instruct` lines:
`Save the files that an MCP tool gives you under /mnt/mcp-downloads.`
and `The user can't open /mnt/mcp-downloads: to show them a file, copy it into the checkout.`,
so that the lines come from the plugin and go when the plugin is turned off.

#### Scenario: The lines

- **WHEN** someone reads `plugins/docker-mcp/plugin.conf`
- **THEN** it holds both `instruct` lines

### Requirement: The tools of the gateway itself

The README of `docker-mcp` SHALL name the tools the gateway adds to itself
(`mcp-find`, `mcp-add`, `mcp-remove`, `code-mode`, `mcp-exec`, `mcp-config-set`, `mcp-create-profile`,
`mcp-activate-profile` and `find-tools`).
It SHALL say that its profile has no rule against them, and show `docker-mcp.d/gateway-tools.yaml`,
a drop-in of the user's that denies them.
It SHALL say that the entry gives the endpoint as the profile does,
so that a change of the profile needs a change of the entry.

#### Scenario: The entry of the README

- **WHEN** someone reads that drop-in
- **THEN** it gives the endpoint as the profile does
  (host, port, path, protocol, enforcement and the three binaries),
  without `allowed_ips`, and lists the nine tools under `deny_rules`

#### Scenario: A profile that changes

- **WHEN** someone reads the page of `docker-mcp` after copying the entry
- **THEN** it says that the entry has to follow a change of the profile

### Requirement: The gateway facts on the page

The README of `docker-mcp` SHALL say that the gateway listens on every interface of the host
unless it is told otherwise, so that the token matters.
It SHALL also say that it makes a token and logs it when `MCP_GATEWAY_AUTH_TOKEN` isn't set.
It SHALL say to run the gateway with `--transport streaming --port 8811`, the port its profile names.

#### Scenario: The two facts

- **WHEN** someone reads the README of the docker-mcp plugin
- **THEN** it says that the gateway listens on every interface by default,
  and that it makes a token and logs it when none is given

### Requirement: The endpoint of the gateway

The profile of `docker-mcp` SHALL name `host.openshell.internal` on port 8811 at the path `/mcp`, with protocol `mcp`,
and SHALL NOT set `allowed_ips`.
OpenShell lets an endpoint named by an exact host connect to private addresses.
It also pins that host alias itself, whatever address the gateway has.

#### Scenario: The endpoint

- **WHEN** someone reads `plugins/docker-mcp/profile.yaml`
- **THEN** it names that host, that port, `/mcp` and `mcp`, and has no `allowed_ips`

### Requirement: A token the gateway doesn't require

The credential of the profile of `docker-mcp` SHALL be `required: false`:
the gateway runs without auth when no plugin has the value.

#### Scenario: The credential of the profile

- **WHEN** someone reads `plugins/docker-mcp/profile.yaml`
- **THEN** its credential has `required: false`

## MODIFIED Requirements

### Requirement: The Docker driver plugin

The `docker` plugin SHALL hold `driver docker` in its `plugin.conf` and define in its `plugin.sh` what's Docker's alone:
the build arguments of BuildKit and the question of its `diagnose` hook.
Through what oshbx provides for a named compute driver, it SHALL build local image chains with Docker.
It SHALL manage the volumes a plugin mounts and their `--driver-config-json` mounts.
It SHALL also check the Docker daemon and sandbox image in `oshbx diagnose`.

#### Scenario: Optional Docker driver

- **WHEN** `plugins/docker` isn't on and `config` sets `from=` or `template=`
- **THEN** oshbx creates and runs sandboxes without invoking `docker` or passing `--driver-config-json`

#### Scenario: No plugin that mounts

- **WHEN** `plugins/docker` is on and no plugin mounts a volume
- **THEN** oshbx builds the image chain with Docker,
  and it creates the sandbox without making a volume and without passing a driver configuration

### Requirement: The mise layer

The mise plugin SHALL bring a layer with `mise` and `/etc/profile.d/mise.sh`,
and hold `check_image mise` in its `plugin.conf`, which runs `mise --version` in the final image.

#### Scenario: The check

- **WHEN** oshbx builds the final image with the plugin on
- **THEN** `mise --version` ran in it, with no network

### Requirement: The tools of a repository

The mise plugin SHALL hold `after_push mise $TARGET` in its `plugin.conf`.
When the repository has a mise config
(`mise.toml`, `.mise.toml`, `.mise/config.toml` or `.config/mise.toml`),
each push SHALL run `mise trust && mise install` in the sandbox, and nothing of the kind without one.
A failure SHALL be a warning: the session starts without the tools.

#### Scenario: A repository with a config

- **WHEN** the repository has a `mise.toml` and a push runs
- **THEN** `mise trust && mise install` ran in the sandbox

#### Scenario: No config

- **WHEN** the repository has no mise config
- **THEN** nothing of the kind runs

#### Scenario: It fails

- **WHEN** oshbx can't install the tools
- **THEN** oshbx warns, says to run `mise install` inside the sandbox, and the push goes on

### Requirement: The Podman driver plugin

The `podman` plugin SHALL hold `driver podman` in its `plugin.conf` and define in its `plugin.sh` what's Podman's alone:
the question of its `diagnose` hook.
Through what oshbx provides for a named compute driver, it SHALL build local image chains with Podman.
It SHALL manage the volumes a plugin mounts and their `--driver-config-json` mounts keyed `podman`.
It SHALL also check Podman and the sandbox image in `oshbx diagnose`.

#### Scenario: Podman instead of Docker

- **WHEN** `plugins/podman` is on, `plugins/docker` isn't, and a session starts
- **THEN** oshbx builds the image chain and creates the sandbox through `podman`,
  and it passes no driver configuration when no plugin mounts a volume

#### Scenario: A plugin that mounts

- **WHEN** `plugins/podman` is on and a plugin mounts a volume
- **THEN** oshbx prepares that volume and passes a driver configuration keyed `podman`

#### Scenario: Docker and Podman on

- **WHEN** `plugins/docker` and `plugins/podman` are both on
- **THEN** oshbx stops before anything runs, names the two and says to run `oshbx plugins disable NAME`

### Requirement: The profile of GitHub comes with the plugin

The `github` plugin SHALL hold a `profile.yaml` that gives `/usr/bin/gh` and `/usr/bin/git` the token of GitHub:
the variable `GH_TOKEN` as `auth_style: bearer` for the `authorization` header,
at `api.github.com` and `github.com` on port 443, read-write.
The profile SHALL list that variable in its `env_vars` and SHALL NOT contain its value.
The plugin SHALL NOT have a `network.yaml`.
With the plugin off, oshbx SHALL NOT give a sandbox a provider of GitHub.

#### Scenario: The plugin is on

- **WHEN** `oshbx setup` runs with the plugin on and OpenShell doesn't know the profile
- **THEN** it lints and imports the profile, and it asks for `GH_TOKEN` and creates the provider `github`

#### Scenario: The plugin is off

- **WHEN** the plugin is off
- **THEN** `oshbx setup` asks OpenShell nothing about the profile,
  and oshbx creates every sandbox without a provider of GitHub

#### Scenario: The plugin turned off after a setup

- **WHEN** the plugin was on at the last `oshbx setup`, is off now because `config` was edited by hand,
  another profile is on, and `oshbx` runs
- **THEN** the session stops and says to run `oshbx setup`,
  and the sandbox oshbx makes after that doesn't get a provider of GitHub

#### Scenario: The profile matches the binaries

- **WHEN** someone reads `plugins/github/profile.yaml`
- **THEN** it declares `GH_TOKEN` as `auth_style: bearer` for the `authorization` header,
  `api.github.com` and `github.com` for `/usr/bin/gh` and `/usr/bin/git`, and the file has no value of the token

#### Scenario: Nothing else

- **WHEN** someone reads `plugins/github`
- **THEN** it has `image/Dockerfile`, `image/profile.sh`, `profile.yaml`, `plugin.conf`,
  `sandbox.sh` and `README.md` alone, and under `image/` the three files of its ask rules

### Requirement: The gateway check of docker-mcp

The `plugin.conf` of the `docker-mcp` plugin SHALL hold a `diagnose` line for `http://127.0.0.1:8811/health`,
whose text names a gateway bound to another address.
`oshbx diagnose` SHALL print `ok` for the link or `FAIL` with that text, and mark the failure.

#### Scenario: The gateway is down

- **WHEN** `oshbx diagnose` runs and nothing answers at `http://127.0.0.1:8811/health`
- **THEN** its output has `FAIL  docker-mcp:` and a text that names `docker0`, and its exit status is 1

#### Scenario: The gateway is up

- **WHEN** `oshbx diagnose` runs and the gateway answers there
- **THEN** its output has `ok    docker-mcp`, and this check isn't what makes it fail

### Requirement: The profile of the Docker MCP Gateway comes with the plugin

The `docker-mcp` plugin SHALL hold a `profile.yaml` with the id `mcp-gateway` that gives `/usr/local/bin/claude`,
`/usr/local/bin/opencode` and `/usr/local/bin/codex` the variable `MCP_GATEWAY_AUTH_TOKEN` as `auth_style: bearer`
for the `authorization` header, at `host.openshell.internal` on port 8811.
It SHALL list the variable in its `env_vars` and SHALL NOT contain its value.
With the plugin off, oshbx SHALL NOT give a sandbox a provider of the gateway.

#### Scenario: The plugin is on

- **WHEN** `oshbx setup` runs with the plugin on and OpenShell doesn't know the profile
- **THEN** it lints and imports the profile, and it creates the provider `mcp-gateway`

#### Scenario: The plugin is off

- **WHEN** the plugin is off
- **THEN** `oshbx setup` asks OpenShell nothing about the profile,
  and oshbx creates every sandbox without a provider of the gateway

#### Scenario: The plugin turned off after a setup

- **WHEN** the plugin was on at the last `oshbx setup`, is off now because `config` was edited by hand,
  another profile is on, and `oshbx` runs
- **THEN** the session stops and says to run `oshbx setup`,
  and the sandbox oshbx makes after that doesn't get a provider of the gateway

#### Scenario: The profile matches the binaries

- **WHEN** someone reads `plugins/docker-mcp/profile.yaml`
- **THEN** it declares `MCP_GATEWAY_AUTH_TOKEN` as `auth_style: bearer` for the `authorization` header,
  `host.openshell.internal` on port 8811 for `/usr/local/bin/claude`,
  `/usr/local/bin/opencode` and `/usr/local/bin/codex`, and the file has no value of the token

#### Scenario: With and without a token

- **WHEN** someone reads the README of the plugin
- **THEN** it gives the variable `MCP_GATEWAY_AUTH_TOKEN` and says where the credential plugins keep it
- **AND** it says that the gateway runs without auth when no plugin has the value

#### Scenario: Nothing else

- **WHEN** someone reads `plugins/docker-mcp`
- **THEN** it has `image/Dockerfile`, `image/MCP_GATEWAY.claude.json`, `image/MCP_GATEWAY.codex.toml`,
  `image/MCP_GATEWAY.opencode.json`, `profile.yaml`, `plugin.conf` and `README.md` alone

## MODIFIED Requirements

### Requirement: The mount of docker-mcp

The `docker-mcp` plugin SHALL mount the volume `docker-mcp-downloads` at `/mnt/mcp-downloads` of the sandbox, read-only.
It SHALL hold the instruction lines that tell the agent to save the files an MCP tool gives it under that directory.
They also say that the user can't open it.

#### Scenario: The mount

- **WHEN** oshbx creates a sandbox with the plugin on
- **THEN** `/mnt/mcp-downloads` of the sandbox is the volume `docker-mcp-downloads`, mounted read-only

#### Scenario: The instruction line

- **WHEN** someone reads the README of the plugin
- **THEN** it says that the plugin brings the lines, and hands none over
