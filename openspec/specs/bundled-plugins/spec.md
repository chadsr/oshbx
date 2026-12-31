# bundled-plugins Specification

## Purpose

The plugins bundled with oshbx each handle one tool.
Docker and Podman get a compute driver plugin.
The other plugins bring the tools of a repository through mise,
the OpenSpec store a repository declares and the skills of the host.
They bring the credentials in pass, in the keychain of macOS and in the Secret Service of Linux.
The access to GitHub comes from them too.
`github` also holds the rule that makes each bundled harness ask the user before a write on GitHub.
`anthropic`, `zai-coding-plan`, `openai`, `opencode-console`,
`ollama-cloud` and `zai` bring a provider profile of OpenShell, one API each.
`docker-mcp` brings the tools of a Docker MCP Gateway on the host through a provider profile.
`uv`, `pnpm` and `npm` install what a lockfile of a repository names, in the sandbox after each push.

## Requirements

### Requirement: The README of a bundled plugin

Each bundled plugin SHALL have a README that describes what it needs on the host and in the sandbox,
and what it declares.

#### Scenario: Needs and declarations

- **WHEN** someone reads the README of a bundled plugin
- **THEN** it describes what the plugin needs on the host and in the sandbox, and what it declares

### Requirement: The Docker driver plugin

The `docker` plugin SHALL hold `driver docker` in its `plugin.conf` and define in its `plugin.sh` what's Docker's alone.
Those are the build arguments of BuildKit and the question of its `diagnose` hook.
Through what oshbx provides for a named compute driver, it SHALL build local image chains with Docker.
It SHALL manage the volumes a plugin mounts and their `--driver-config-json` mounts,
and check the Docker daemon and sandbox image in `oshbx diagnose`.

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
each push SHALL run `mise trust` in the sandbox, and nothing of the kind without one.
The first push into a sandbox SHALL run `mise install` too.
Each later push SHALL run it when the mise config or the lock file of the checkout changed since the last install in
that sandbox.
The files it compares SHALL be the four configs and `mise.lock`.
A failure SHALL be a warning: the session starts without the tools.

#### Scenario: A repository with a config

- **WHEN** the repository has a `mise.toml` and a push runs into a sandbox that never installed its tools
- **THEN** `mise trust && mise install` ran in the sandbox

#### Scenario: Nothing changed

- **WHEN** a push runs again into the same sandbox, and the configs and `mise.lock` are as they were at the last install
- **THEN** `mise trust` ran in the sandbox and `mise install` didn't

#### Scenario: A config changed

- **WHEN** `mise.toml` or `mise.lock` changed since the last install in the sandbox
- **THEN** `mise trust && mise install` ran in the sandbox

#### Scenario: A replacement sandbox

- **WHEN** oshbx replaced the sandbox and a push runs
- **THEN** `mise trust && mise install` ran in the sandbox, since a new sandbox doesn't record an install

#### Scenario: No config

- **WHEN** the repository has no mise config
- **THEN** nothing of the kind runs

#### Scenario: It fails

- **WHEN** oshbx can't install the tools
- **THEN** oshbx warns, says to run `mise install` inside the sandbox, and the push goes on

### Requirement: The download hosts

The `network.yaml` of the mise plugin SHALL hold the hosts mise downloads tools from,
and they SHALL join the policy of every sandbox made with the plugin on.
A user who needs other hosts, such as a mirror, replaces that file with one naming them.

#### Scenario: The hosts

- **WHEN** a session starts with the mise plugin on
- **THEN** every host of the plugin's `network.yaml` is in the policy of the sandbox

#### Scenario: A mirror

- **WHEN** the `network.yaml` of the plugin lists a mirror instead of the hosts it came with
- **THEN** the policy of the sandbox contains that mirror, and none of the hosts it came with

### Requirement: The openspec layer

The openspec plugin SHALL bring a layer with the `openspec` binary,
`OPENSPEC_TELEMETRY=0` and `/etc/profile.d/openspec.sh`, which holds it `readonly`.

#### Scenario: The binary runs

- **WHEN** oshbx builds the final image with the plugin on
- **THEN** `openspec --version` runs in it, with no network, and `OPENSPEC_TELEMETRY` is `0`

### Requirement: The store a repository declares

The openspec plugin SHALL declare an extra checkout for a repository whose `openspec/config.yaml` holds `store: ID`.
The checkout of that store on the host, at the path the host's `openspec context` gives,
goes to `/sandbox/openspec-store-ID` in the sandbox.
The directory is directly below the home, where it can't move.

#### Scenario: A declared store

- **WHEN** a repository declares a store and `oshbx push` runs
- **THEN** oshbx pushes the store to `/sandbox/openspec-store-ID`, and the plugin registers it in the sandbox

#### Scenario: A repository with specs of its own

- **WHEN** a repository's `openspec/config.yaml` has no `store:`
- **THEN** the plugin doesn't declare an extra checkout for it

### Requirement: The openspec configuration goes in

After each push the openspec plugin SHALL remove `/sandbox/.config/openspec`
and copy the host's `${XDG_CONFIG_HOME:-$HOME/.config}/openspec` there, following links.
After the push of every checkout, it SHALL register each store in the sandbox under the id the repository declares.
It SHALL pass the confirmation the command needs, since the sandbox has no terminal to answer.
A failure is a warning.

#### Scenario: The configuration of the host

- **WHEN** the host has an openspec configuration and a push runs
- **THEN** a copy of it's in the sandbox, and a file the agent planted there before no longer exists

#### Scenario: A store without identity metadata

- **WHEN** a repository declares a store that ignores `.openspec-store/` on the host, and a push runs
- **THEN** the sandbox has no `.openspec-store/store.yaml` for that store,
  and the plugin registers it there with `--id` set to the id the repository declares, and with `--yes`

### Requirement: A repository chooses its stores

A repository SHALL choose the stores to sync by the `store:` id in its `openspec/config.yaml`.
The edits of the agent to that store SHALL come back into the checkout of the host.
The README SHALL say to open a repository with oshbx when it's trusted with that, and at no other time.

#### Scenario: The README says so

- **WHEN** someone reads the README of the openspec plugin
- **THEN** it says that a repository chooses the stores to sync.
  It says to open a repository when it's trusted with that, and at no other time

### Requirement: The credentials in pass

The pass plugin SHALL give, in its `credential` hook, each credential of a profile:
the entry `openshell/NAME` of the password store, at `$PASSWORD_STORE_DIR` or `$HOME/.password-store`.
`oshbx setup` SHALL ask it when it's the default credential plugin.

#### Scenario: An entry for the pass plugin

- **WHEN** a profile gives a credential and the entry exists
- **THEN** its value comes from `pass show openshell/NAME`

#### Scenario: A missing entry

- **WHEN** the entry doesn't exist
- **THEN** the setup stops and names `pass insert openshell/NAME`

#### Scenario: pass can't show it

- **WHEN** `pass show` fails
- **THEN** the setup stops and says that `pass` can't show the entry

### Requirement: The credentials in the keychain

The keychain-macos plugin SHALL give, in its `credential` hook, each credential of a profile:
the generic password of service `openshell` and account `NAME` in the keychain of macOS.
Where `security` isn't on PATH, the hook SHALL return 1, which says that the plugin gives none.

#### Scenario: An entry for the keychain-macos plugin

- **WHEN** a profile gives a credential and the keychain has the entry
- **THEN** its value comes from `security find-generic-password -s openshell -a NAME -w`

#### Scenario: The tool is missing

- **WHEN** `security` isn't on PATH
- **THEN** the keychain-macos plugin returns 1, and the setup says to set another default

#### Scenario: A missing entry

- **WHEN** the keychain doesn't have the entry
- **THEN** the setup stops and names `security add-generic-password -U -s openshell -a NAME -w`

#### Scenario: The keychain can't show it

- **WHEN** `security` fails for another reason, as when the user denies access to the keychain
- **THEN** the setup stops and says that the keychain can't show the entry

### Requirement: The credentials in the Secret Service

The secret-service-linux plugin SHALL give, in its `credential` hook, each credential of a profile:
the secret with the attributes `service=openshell` and `username=NAME` in the Secret Service.
Where `secret-tool` isn't on PATH, the setup SHALL stop and say which package has the tool.

#### Scenario: An entry for the secret-service-linux plugin

- **WHEN** a profile gives a credential and the Secret Service has the entry
- **THEN** its value comes from `secret-tool lookup service openshell username NAME`

#### Scenario: The tool is missing

- **WHEN** `secret-tool` isn't on PATH
- **THEN** the setup stops and says which package has `secret-tool`

#### Scenario: No entry, or no Secret Service

- **WHEN** `secret-tool lookup` doesn't give a secret, as on a host without a desktop session
- **THEN** the setup stops and names `secret-tool store --label="openshell NAME" service openshell username NAME`

### Requirement: The skills of the host

After each push the skills plugin SHALL remove `/sandbox/.agents/skills`
and copy the host's `$HOME/.agents/skills` there, following the link when it's one.
Without that directory, it SHALL warn that the sandbox runs without skills.

#### Scenario: Skills go in

- **WHEN** the host has `$HOME/.agents/skills` and a push runs
- **THEN** a copy of it's at `/sandbox/.agents/skills`, and a skill the agent planted there before no longer exists

#### Scenario: No skills

- **WHEN** the host has no `$HOME/.agents/skills`
- **THEN** oshbx warns that the sandbox runs without skills

### Requirement: The host's skills and configuration go in through their plugins

The skills and the OpenSpec configuration of the host SHALL reach the sandbox through the plugins that bring them
and in no other way.
With a plugin off, its part doesn't go in.

#### Scenario: Both plugins off

- **WHEN** the skills plugin and the openspec plugin are both off
- **THEN** a push leaves the skills and the OpenSpec configuration of the host out

### Requirement: The Podman driver plugin

The `podman` plugin SHALL hold `driver podman` in its `plugin.conf` and define in its `plugin.sh` what's Podman's alone:
the question of its `diagnose` hook.
Through what oshbx provides for a named compute driver, it SHALL build local image chains with Podman.
It SHALL manage the volumes a plugin mounts and their `--driver-config-json` mounts keyed `podman`,
and check Podman and the sandbox image in `oshbx diagnose`.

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

### Requirement: The profile of the Anthropic API

The `anthropic` plugin SHALL hold a `profile.yaml` that gives the `claude`
and `opencode` binaries the key of the Anthropic API.
The profile sends it the way Claude Code sends one:
the variable `ANTHROPIC_API_KEY` as `auth_style: header` for the `x-api-key` header, for `api.anthropic.com` alone.
The profile SHALL name that variable and SHALL NOT contain a value of it.
The plugin SHALL hold `README.md` and nothing else.

#### Scenario: The profile matches the binaries

- **WHEN** someone reads `plugins/anthropic/profile.yaml`
- **THEN** it declares `ANTHROPIC_API_KEY` as `auth_style: header` for the `x-api-key` header,
  and `api.anthropic.com` for `/usr/local/bin/claude` and `/usr/local/bin/opencode`

#### Scenario: Nothing else

- **WHEN** someone reads `plugins/anthropic`
- **THEN** it holds `profile.yaml` and `README.md` alone

### Requirement: The profile of the Z.ai coding plan

The `zai-coding-plan` plugin SHALL hold a `profile.yaml`
that gives the `opencode` binary the key of the Z.ai coding plan:
the variable `ZAI_CODING_PLAN_API_KEY` as `auth_style: bearer` for the `authorization` header, for `api.z.ai`.
The profile SHALL name that variable and SHALL NOT contain a value of it.
The plugin SHALL hold `README.md` and nothing else.

#### Scenario: The profile matches the binary

- **WHEN** someone reads `plugins/zai-coding-plan/profile.yaml`
- **THEN** it declares `ZAI_CODING_PLAN_API_KEY` as `auth_style: bearer` for the `authorization` header,
  and `api.z.ai` for `/usr/local/bin/opencode`

#### Scenario: Nothing else

- **WHEN** someone reads `plugins/zai-coding-plan`
- **THEN** it holds `profile.yaml` and `README.md` alone

### Requirement: The profile of the OpenAI API

The `openai` plugin SHALL hold a `profile.yaml` that gives the `opencode` binary
and the `codex` binary the key of the OpenAI API through the variable `OPENAI_API_KEY`,
as `auth_style: bearer` for the `authorization` header.
Its endpoint SHALL be `api.openai.com` with no `path`, because that host serves that API alone.
The profile SHALL name that variable and SHALL NOT contain a value of it.
The plugin SHALL hold `README.md` and nothing else.

#### Scenario: The profile matches the binary

- **WHEN** someone reads `plugins/openai/profile.yaml`
- **THEN** it declares `OPENAI_API_KEY` as `auth_style: bearer` for the `authorization` header,
  and `api.openai.com` with no `path` for `/usr/local/bin/opencode` and for `/usr/local/lib/codex/bin/codex`

#### Scenario: Nothing else

- **WHEN** someone reads `plugins/openai`
- **THEN** it holds `profile.yaml` and `README.md` alone

### Requirement: The profile of the OpenCode Console

The `opencode-console` plugin SHALL hold a `profile.yaml`
that gives the `opencode` binary the key of the OpenCode Console through the variable `OPENCODE_API_KEY`,
as `auth_style: bearer` for the `authorization` header.
Its endpoint SHALL be `opencode.ai` under the path `/inference/**` alone,
which covers the models of the Console and every plan of OpenCode Go.
The profile SHALL name that variable and SHALL NOT contain a value of it.
The plugin SHALL hold `README.md` and nothing else.

#### Scenario: The profile matches the binary

- **WHEN** someone reads `plugins/opencode-console/profile.yaml`
- **THEN** it declares `OPENCODE_API_KEY` as `auth_style: bearer` for the `authorization` header,
  and `opencode.ai` with `path: /inference/**` for `/usr/local/bin/opencode`

#### Scenario: One profile for every plan

- **WHEN** the agent calls a model of the Console under `/inference/openai/v1`,
  or a model of a plan of OpenCode Go under `/inference/go/openai/v1`
- **THEN** the key resolves for both, from the one variable

#### Scenario: Nothing else

- **WHEN** someone reads `plugins/opencode-console`
- **THEN** it holds `profile.yaml` and `README.md` alone

### Requirement: The profile of Ollama Cloud

The `ollama-cloud` plugin SHALL hold a `profile.yaml`
that gives the `opencode` binary the key of Ollama Cloud through the variable `OLLAMA_API_KEY`,
as `auth_style: bearer` for the `authorization` header.
Its endpoint SHALL be `ollama.com` under the path `/v1/**` alone, because the host serves more than that API.
The profile SHALL name that variable and SHALL NOT contain a value of it.
The plugin SHALL hold `README.md` and nothing else.

#### Scenario: The profile matches the binary

- **WHEN** someone reads `plugins/ollama-cloud/profile.yaml`
- **THEN** it declares `OLLAMA_API_KEY` as `auth_style: bearer` for the `authorization` header,
  and `ollama.com` with `path: /v1/**` for `/usr/local/bin/opencode`

#### Scenario: Nothing else

- **WHEN** someone reads `plugins/ollama-cloud`
- **THEN** it holds `profile.yaml` and `README.md` alone

### Requirement: The profile of the Z.ai API

The `zai` plugin SHALL hold a `profile.yaml`
that gives the `opencode` binary the key of the Z.ai API outside the coding plan.
The key goes through the variable `ZAI_API_KEY`, as `auth_style: bearer` for the `authorization` header.
Its endpoint SHALL be `api.z.ai` under the path `/api/paas/v4/**` alone, because the host serves the coding plan too.
The profile SHALL name that variable and SHALL NOT contain a value of it.
The plugin SHALL hold `README.md` and nothing else.

#### Scenario: The profile matches the binary

- **WHEN** someone reads `plugins/zai/profile.yaml`
- **THEN** it declares `ZAI_API_KEY` as `auth_style: bearer` for the `authorization` header,
  and `api.z.ai` with `path: /api/paas/v4/**` for `/usr/local/bin/opencode`

#### Scenario: Nothing else

- **WHEN** someone reads `plugins/zai`
- **THEN** it holds `profile.yaml` and `README.md` alone

### Requirement: One variable a profile

No two bundled provider plugins SHALL name one credential variable,
so that any two are on together without a collision in the sandbox.
The README of each SHALL name its variable, and no README SHALL hold a value of one.

#### Scenario: Any two on together

- **WHEN** someone reads the `profile.yaml` of each bundled provider plugin
- **THEN** no variable is in two of them

### Requirement: The GitHub layer

The `github` plugin SHALL hold an `image/Dockerfile` that installs the `github-cli` package of Alpine
and sets `GH_NO_UPDATE_NOTIFIER=1`, and an `image/profile.sh` that marks it readonly.
Once for each build, `gh --version` SHALL run in the final image, with no network.
Where the base image has no `apk`, the build SHALL stop and state the base.

#### Scenario: The check

- **WHEN** oshbx builds the final image with the plugin on
- **THEN** `gh --version` ran in it, with no network

#### Scenario: A base without apk

- **WHEN** the base image has no `apk`
- **THEN** the build stops with a message that says which base it is and to build on alpine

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

### Requirement: Git takes its token from `gh`

After each push, the `github` plugin SHALL make git in the sandbox take its credential
for `https://github.com` from `gh`, and read `git@github.com:` and `ssh://git@github.com/` as `https://github.com/`.
Where that fails, oshbx SHALL warn and the push SHALL go on.

#### Scenario: A push

- **WHEN** a push runs with the plugin on
- **THEN** `gh auth setup-git` ran in the sandbox,
  and git there reads `git@github.com:one/two.git` as `https://github.com/one/two.git`

#### Scenario: The plugin is off

- **WHEN** a push runs with the plugin off
- **THEN** `gh` didn't run in the sandbox

#### Scenario: It fails

- **WHEN** `gh auth setup-git` fails in the sandbox
- **THEN** oshbx warns, says to run `gh auth setup-git` inside the sandbox, and the push goes on

### Requirement: The github plugin asks before a write on GitHub

With the plugin on, each bundled harness SHALL ask the user before the agent runs `git push`
or a command of `gh` of the list below.
The rules of the plugin SHALL be for these commands alone.
With the plugin off, every bundled harness SHALL run without these rules.

#### Scenario: A write asks

- **WHEN** a session runs with the plugin on and the agent runs `git push`, `gh pr create` or `gh secret set`
- **THEN** the harness asks the user before the command runs, and a refusal sends nothing to GitHub

#### Scenario: The list

- **WHEN** someone reads the file of a harness under `plugins/github/image/`
- **THEN** its rules are for these commands alone: `git push`; `gh api`; `gh pr` with `close`, `comment`, `create`,
  `edit`, `merge`, `ready`, `reopen`, `review`; `gh issue` with `close`, `comment`, `create`, `delete`, `edit`,
  `reopen`, `transfer`; `gh repo` with `archive`, `create`, `delete`, `edit`, `fork`, `rename`;
  `gh release` with `create`, `delete`, `upload`; `gh secret set`; `gh workflow run`; `gh gist` with `create`, `delete`,
  `edit`

#### Scenario: A read asks nothing

- **WHEN** a session runs with the plugin on and the agent runs `gh pr view` or `gh pr list`
- **THEN** each bundled harness asks nothing

#### Scenario: The plugin is off

- **WHEN** oshbx builds the chain with the plugin off
- **THEN** no bundled harness has a rule of the plugin

### Requirement: The github plugin holds its ask rules alone

The plugin SHALL hold its ask rules in one file for each bundled harness under `image/`,
and nowhere else. oshbx SHALL put none of them in the bundled configuration of a harness.
The README of the plugin SHALL say which commands ask.

#### Scenario: Only the plugin holds the rules

- **WHEN** someone reads the bundled configuration of each harness and `plugins/github/image/`
- **THEN** no rule of a harness names `gh` or `git push`, and one file of the plugin names them for each harness

#### Scenario: The README says which commands ask

- **WHEN** someone reads the README of the plugin
- **THEN** it says that each command of the list asks

### Requirement: The layer of the github plugin copies its ask rules

The `Dockerfile` of the plugin SHALL copy a file of ask rules into the directory of each bundled harness.
Then it SHALL run each script of the fixed list that the layers before it installed.
It SHALL read the configuration of Codex back when the layer of Codex is before it.

#### Scenario: The rules reach each harness

- **WHEN** someone reads the `Dockerfile` of the plugin
- **THEN** it copies a file of ask rules into `/etc/claude-code/managed-settings.d/`,
  into `/etc/codex/ask/` and into `/etc/opencode/ask/`, and runs each script of the fixed list after that.
  It reads the configuration of Codex back with `codex app-server --print-startup-config`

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

### Requirement: The layer of docker-mcp

The `docker-mcp` plugin SHALL hold an `image/Dockerfile` that adds the definition of one MCP server, `MCP_GATEWAY`,
to the fixed list of each bundled harness: `/etc/opencode/mcp/MCP_GATEWAY.json`,
`/etc/claude-code/mcp/MCP_GATEWAY.json` and `/etc/codex/mcp/MCP_GATEWAY.toml`.
The layer SHALL run each script of the fixed list that the layers before it installed.
It SHALL write nothing else, and never a file that a harness reads its MCP servers from.

#### Scenario: The server in OpenCode

- **WHEN** someone reads `/etc/opencode/mcp/MCP_GATEWAY.json` of the final image
- **THEN** it defines `MCP_GATEWAY` at `http://host.openshell.internal:8811/mcp`, of the type `remote`,
  with the header `Authorization: Bearer {env:MCP_GATEWAY_AUTH_TOKEN}` and no OAuth

#### Scenario: The server in Claude Code

- **WHEN** someone reads `/etc/claude-code/mcp/MCP_GATEWAY.json` of the final image
- **THEN** it defines `MCP_GATEWAY` at `http://host.openshell.internal:8811/mcp`, of the type `http`,
  with the header `Authorization: Bearer ${MCP_GATEWAY_AUTH_TOKEN}`

#### Scenario: The server in Codex

- **WHEN** someone reads `/etc/codex/mcp/MCP_GATEWAY.toml` of the final image
- **THEN** it has `url = "http://host.openshell.internal:8811/mcp"`
  and `bearer_token_env_var = "MCP_GATEWAY_AUTH_TOKEN"`

#### Scenario: No other file changes

- **WHEN** someone reads `plugins/docker-mcp/image/Dockerfile`
- **THEN** it copies its three files into the directories of the fixed list alone and runs the scripts.
  It edits no file of a harness and no file of the sandbox instructions

#### Scenario: A server of their own

- **WHEN** someone reads the README of the plugin
- **THEN** it says that each harness loads its MCP servers from the fixed list alone,
  and shows how a plugin of the user adds one

### Requirement: The limit of a call of docker-mcp

The definition of `MCP_GATEWAY` SHALL limit a call of a tool to 300 seconds in each bundled harness,
in the form of its harness.
That way a call ends when the gateway is down or stuck.
The README SHALL say the limit, and how a user sets another in a copy of the plugin.

#### Scenario: The limit in OpenCode

- **WHEN** someone reads `/etc/opencode/mcp/MCP_GATEWAY.json` of the final image
- **THEN** it has `timeout` with `execution` set to `300000`, in milliseconds

#### Scenario: The limit in Claude Code

- **WHEN** someone reads `/etc/claude-code/mcp/MCP_GATEWAY.json` of the final image
- **THEN** it has `timeout` set to `300000`, in milliseconds

#### Scenario: The limit in Codex

- **WHEN** someone reads `/etc/codex/mcp/MCP_GATEWAY.toml` of the final image
- **THEN** it has `tool_timeout_sec = 300`

#### Scenario: One limit

- **WHEN** someone reads the three files
- **THEN** they name the same number of seconds

#### Scenario: A limit of their own

- **WHEN** someone reads the README of the plugin
- **THEN** it says that a call of a tool ends at the limit, and how to change the number in a copy of the plugin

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

### Requirement: The gateway allows every tool

The endpoint of the profile SHALL allow every core MCP method: `allow_all_known_mcp_methods: true`,
and the revisions `2025-03-26`, `2025-06-18`, `2025-11-25` and `2026-07-28`.
The profile SHALL have no `rules` and no `deny_rules`.

#### Scenario: Any tool

- **WHEN** a harness that the profile lists calls a tool of the gateway
- **THEN** OpenShell lets the call through, whatever the name of the tool

#### Scenario: Any revision

- **WHEN** such a harness sends a request in one of the four revisions, or with no revision in the header
- **THEN** OpenShell accepts the revision of the request

#### Scenario: No rule

- **WHEN** someone reads `plugins/docker-mcp/profile.yaml`
- **THEN** it has no `rules` and no `deny_rules`

#### Scenario: An allowlist of their own

- **WHEN** someone reads the README of the plugin
- **THEN** it shows how to copy the plugin into the plugins directory of the oshbx config.
  It shows how to add a `rules` entry with `tool: any`, which lets the calls of those tools through alone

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
- **THEN** it says that the tools come back on the same platform, are installed again on another one.
  It says where the archive is, how big it gets and which file to remove

### Requirement: The network rules of mise

The README of `mise` SHALL say that a `*.yaml` file of `mise.d/` adds rules after those of its own `network.yaml`,
as `sandbox-policy` says.
It SHALL say that the line `network` alone in a `*.conf` drop-in of that directory drops the rules of its own file.
It SHALL show how to change one: `mise.d/10-reset.conf` with `network` alone,
and `mise.d/20-mine.yaml` holding the entries of the plugin's own file.
Those start with `mise_`.

#### Scenario: The page says so

- **WHEN** someone reads the README of the mise plugin
- **THEN** it names `mise.d/` and says that a `*.yaml` file there adds rules and
  that `network` alone drops the rules of its own file.
  It shows `10-reset.conf` with `20-mine.yaml` holding the entries that start with `mise_`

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
It SHALL say that the entry gives the endpoint as the profile does.
A change of the profile then needs a change of the entry.

#### Scenario: The entry of the README

- **WHEN** someone reads that drop-in
- **THEN** it gives the endpoint as the profile does
  (host, port, path, protocol, enforcement, revisions and the three binaries),
  without `allowed_ips`, and lists the nine tools under `deny_rules`

#### Scenario: A profile that changes

- **WHEN** someone reads the page of `docker-mcp` after copying the entry
- **THEN** it says that the entry has to follow a change of the profile

### Requirement: The gateway facts on the page

The README of `docker-mcp` SHALL say that the gateway listens on every interface of the host
unless it is told otherwise.
The token matters because of that, and it SHALL say that the gateway makes a token and logs it
when `MCP_GATEWAY_AUTH_TOKEN` isn't set.
It SHALL say to run the gateway with `--transport streaming --port 8811`, the port its profile names.

#### Scenario: The two facts

- **WHEN** someone reads the README of the docker-mcp plugin
- **THEN** it says that the gateway listens on every interface by default,
  and that it makes a token and logs it when none is given

### Requirement: The endpoint of the gateway

The profile of `docker-mcp` SHALL name `host.openshell.internal` on port 8811 at the path `/mcp`, with protocol `mcp`,
and SHALL NOT set `allowed_ips`.
OpenShell lets an endpoint named by an exact host connect to private addresses.
It pins that host alias itself, whatever address the gateway has.

#### Scenario: The endpoint

- **WHEN** someone reads `plugins/docker-mcp/profile.yaml`
- **THEN** it names that host, that port, `/mcp` and `mcp`, and has no `allowed_ips`

### Requirement: A token the gateway doesn't require

The credential of the profile of `docker-mcp` SHALL be `required: false`:
the gateway runs without auth when no plugin has the value.

#### Scenario: The credential of the profile

- **WHEN** someone reads `plugins/docker-mcp/profile.yaml`
- **THEN** its credential has `required: false`

### Requirement: The environment of a uv project

The uv plugin SHALL hold `after_push uv $TARGET` in its `plugin.conf`.
When the checkout the session opens has a `uv.lock`, each push SHALL run `uv sync --locked` in the sandbox.
That installs from the lock and leaves the lock and the project as they are.
Without one nothing of the kind SHALL run.
A failure SHALL be a warning: the session starts without the dependencies.

#### Scenario: A repository with a lock

- **WHEN** the checkout the session opens has a `uv.lock` and a push runs
- **THEN** `uv sync --locked` ran in the sandbox, after the upload

#### Scenario: No lock

- **WHEN** the checkout the session opens has no `uv.lock`
- **THEN** nothing of the kind runs

#### Scenario: It fails

- **WHEN** uv can't install the dependencies
- **THEN** oshbx warns with what the sandbox said, which says to run `uv sync` inside the sandbox, and the push goes on

#### Scenario: The sandbox has no uv

- **WHEN** the checkout the session opens has a `uv.lock` and the sandbox has no `uv`
- **THEN** oshbx warns that the sandbox has no `uv`, and the push goes on

### Requirement: The environment of a pnpm project

The pnpm plugin SHALL hold `after_push pnpm $TARGET` in its `plugin.conf`.
When the checkout the session opens has a `pnpm-lock.yaml`,
each push SHALL run `pnpm install --frozen-lockfile` in the sandbox.
That installs from the lock and leaves the lock and the project as they are.
Without one nothing of the kind SHALL run.
A failure SHALL be a warning: the session starts without the dependencies.

#### Scenario: A repository with a lock

- **WHEN** the checkout the session opens has a `pnpm-lock.yaml` and a push runs
- **THEN** `pnpm install --frozen-lockfile` ran in the sandbox, after the upload

#### Scenario: No lock

- **WHEN** the checkout the session opens has no `pnpm-lock.yaml`
- **THEN** nothing of the kind runs

#### Scenario: It fails

- **WHEN** pnpm can't install the dependencies
- **THEN** oshbx warns with what the sandbox said, which says to run `pnpm install` inside the sandbox,
  and the push goes on

#### Scenario: The sandbox has no pnpm

- **WHEN** the checkout the session opens has a `pnpm-lock.yaml` and the sandbox has no `pnpm`
- **THEN** oshbx warns that the sandbox has no `pnpm`, and the push goes on

### Requirement: The environment of an npm project

The npm plugin SHALL hold `after_push npm $TARGET` in its `plugin.conf`.
When the checkout the session opens has a `package-lock.json`, each push SHALL run `npm ci` in the sandbox.
That installs from the lock and leaves the lock and the project as they are.
Without one nothing of the kind SHALL run.
A failure SHALL be a warning: the session starts without the dependencies.

#### Scenario: A repository with a lock

- **WHEN** the checkout the session opens has a `package-lock.json` and a push runs
- **THEN** `npm ci` ran in the sandbox, after the upload

#### Scenario: No lock

- **WHEN** the checkout the session opens has no `package-lock.json`
- **THEN** nothing of the kind runs

#### Scenario: It fails

- **WHEN** npm can't install the dependencies
- **THEN** oshbx warns with what the sandbox said, which says to run `npm ci` inside the sandbox, and the push goes on

#### Scenario: The sandbox has no npm

- **WHEN** the checkout the session opens has a `package-lock.json` and the sandbox has no `npm`
- **THEN** oshbx warns that the sandbox has no `npm`, and the push goes on

### Requirement: The uv layer

The uv plugin SHALL bring a layer with `uv` at `/usr/local/bin/uv`, built for the libc of the base,
and hold `check_image uv` in its `plugin.conf`, which runs `uv --version` in the final image.

#### Scenario: The check

- **WHEN** oshbx builds the final image on the alpine base with the plugin on
- **THEN** `uv --version` ran in it, with no network

#### Scenario: A base with glibc

- **WHEN** someone builds the layer on a base with glibc
- **THEN** `uv --version` runs there

### Requirement: The pnpm layer

The pnpm plugin SHALL bring a layer with `pnpm` at `/usr/local/bin/pnpm` and Node.js at `/usr/local/bin/node`,
built for the libc of the base.
It SHALL hold `check_image pnpm` in its `plugin.conf`, which runs `pnpm --version` in the final image.
Its README SHALL name the Node the layer brings, say that `.nvmrc`, `.node-version` and `engines` are not read.
It SHALL name `devEngines.runtime` in `package.json` as the way of pnpm itself.

#### Scenario: The check

- **WHEN** oshbx builds the final image on the alpine base with the plugin on
- **THEN** `pnpm --version` ran in it, with no network

#### Scenario: A base with glibc

- **WHEN** someone builds the layer on a base with glibc
- **THEN** `pnpm --version` and `node --version` run there

#### Scenario: The README

- **WHEN** someone reads the README of the pnpm plugin
- **THEN** it says which Node the layer brings, that `.nvmrc`, `.node-version` and `engines` are not read,
  and that `devEngines.runtime` in the `package.json` of the repository makes pnpm fetch a Node

### Requirement: The npm layer

The npm plugin SHALL bring a layer with Node.js at `/usr/local/bin/node` and `npm` at `/usr/local/bin/npm`,
built for the libc of the base.
It SHALL hold `check_image npm` in its `plugin.conf`, which runs `npm --version` in the final image.
Its README SHALL name the Node the layer brings, say that `.nvmrc`, `.node-version` and `engines` are not read.
It SHALL say that an install on another Node fails under `engine-strict`.

#### Scenario: The check

- **WHEN** oshbx builds the final image on the alpine base with the plugin on
- **THEN** `npm --version` ran in it, with no network

#### Scenario: A base with glibc

- **WHEN** someone builds the layer on a base with glibc
- **THEN** `npm --version` and `node --version` run there

#### Scenario: The README

- **WHEN** someone reads the README of the npm plugin
- **THEN** it says which Node the layer brings, that `.nvmrc`, `.node-version` and `engines` are not read,
  and that an install on another Node fails under `engine-strict`

### Requirement: The cache of uv

The uv plugin SHALL hold `cache /sandbox/.cache/uv` and `cache /sandbox/.local/share/uv` in its `plugin.conf`,
which are where uv keeps what it downloads, the Pythons it manages among them.
A sandbox it replaces SHALL start with the contents of the caches when the platform is the same,
and download again otherwise.
Its README SHALL say so, and say where the archive is, how big it gets and which file to remove to drop it.

#### Scenario: A replacement sandbox

- **WHEN** a session installed the dependencies and oshbx replaces the sandbox on the same platform
- **THEN** the new sandbox starts with the caches, and the push installs from them

#### Scenario: The README

- **WHEN** someone reads the README of the uv plugin
- **THEN** it says that the cache comes back on the same platform and is downloaded again on another one.
  It says where the archive is, how big it gets and which file to remove

### Requirement: The cache of pnpm

The pnpm plugin SHALL hold `cache /sandbox/.local/share/pnpm` in its `plugin.conf`,
which is where pnpm keeps its store and the versions of itself it downloads.
A sandbox it replaces SHALL start with the contents of the cache when the platform is the same,
and download again otherwise.
Its README SHALL say so, and say where the archive is, how big it gets and which file to remove to drop it.

#### Scenario: A replacement sandbox

- **WHEN** a session installed the dependencies and oshbx replaces the sandbox on the same platform
- **THEN** the new sandbox starts with the cache, and the push installs from it

#### Scenario: The README

- **WHEN** someone reads the README of the pnpm plugin
- **THEN** it says that the cache comes back on the same platform and is downloaded again on another one.
  It says where the archive is, how big it gets and which file to remove

### Requirement: The cache of npm

The npm plugin SHALL hold `cache /sandbox/.npm/_cacache` in its `plugin.conf`,
which is where npm keeps what it downloads.
The logs npm writes at each run SHALL stay outside it, so that an install with nothing to do leaves the cache as it was.
A sandbox it replaces SHALL start with the contents of the cache when the platform is the same,
and download again otherwise.
Its README SHALL say so, and say where the archive is, how big it gets and which file to remove to drop it.

#### Scenario: A replacement sandbox

- **WHEN** a session installed the dependencies and oshbx replaces the sandbox on the same platform
- **THEN** the new sandbox starts with the cache, and the push installs from it

#### Scenario: The README

- **WHEN** someone reads the README of the npm plugin
- **THEN** it says that the cache comes back on the same platform and is downloaded again on another one.
  It says where the archive is, how big it gets and which file to remove

### Requirement: The network rules of uv

The `network.yaml` of the uv plugin SHALL hold the hosts of PyPI and of GitHub, for the Pythons uv manages.
The keys start with `uv_` and are bound to `/usr/local/bin/uv`.
They SHALL join the policy of every sandbox made with the plugin on.
Its README SHALL say how to add a host or drop the rules that come with the plugin, using a drop-in.

#### Scenario: The hosts

- **WHEN** a session starts with the plugin on and no other plugin
- **THEN** the policy of the sandbox has every host of its `network.yaml`

#### Scenario: The page says so

- **WHEN** someone reads the README of the uv plugin
- **THEN** it names `uv.d/` and shows `10-reset.conf` with `network` alone and a `*.yaml` drop-in that adds a host.
  It says that a drop-in adds its rules after the ones that come with the plugin

### Requirement: The network rules of pnpm

The `network.yaml` of the pnpm plugin SHALL hold the npm registry and `nodejs.org`,
for the Node that `devEngines.runtime` of the repository names.
The keys start with `pnpm_` and are bound to `/usr/local/bin/pnpm`.
They SHALL join the policy of every sandbox made with the plugin on.
Its README SHALL say how to add a host or drop the rules that come with the plugin, using a drop-in.

#### Scenario: The hosts

- **WHEN** a session starts with the plugin on and no other plugin
- **THEN** the policy of the sandbox has every host of its `network.yaml`

#### Scenario: The page says so

- **WHEN** someone reads the README of the pnpm plugin
- **THEN** it names `pnpm.d/` and shows `10-reset.conf` with `network` alone and a `*.yaml` drop-in that adds a host.
  It says that a drop-in adds its rules after the ones that come with the plugin

### Requirement: The network rules of npm

The `network.yaml` of the npm plugin SHALL hold the npm registry,
with keys that start with `npm_` and bound to `/usr/local/bin/node`, which is the process npm downloads in.
They SHALL join the policy of every sandbox made with the plugin on.
Its README SHALL say that every `node` process has the rule,
and how to add a host or drop the rules that come with the plugin.

#### Scenario: The hosts

- **WHEN** a session starts with the plugin on and no other plugin
- **THEN** the policy of the sandbox has every host of its `network.yaml`

#### Scenario: The page says so

- **WHEN** someone reads the README of the npm plugin
- **THEN** it says that every `node` process has the rule and names `npm.d/`,
  and it shows `10-reset.conf` with `network` alone and a `*.yaml` drop-in that adds a host

### Requirement: The install stays in the sandbox

uv, pnpm and npm SHALL write what they install into the checkout: `.venv`, `node_modules` and `node_modules`.
Git in the sandbox SHALL ignore that directory from then on, whether or not the repository ignores it.
A pull SHALL NOT bring it to the host, and a later push SHALL NOT remove it.

#### Scenario: A repository that doesn't ignore it

- **WHEN** the checkout the session opens has a lockfile, its repository has no ignore for the directory of the install,
  and a push runs
- **THEN** git in the sandbox ignores the directory, a pull leaves it out and the next push keeps it
