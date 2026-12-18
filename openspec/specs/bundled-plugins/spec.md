# bundled-plugins Specification

## Purpose

The plugins bundled with oshbx each handle one tool.
Docker and Podman get a compute driver plugin.
The other plugins bring the tools of a repository through mise, the OpenSpec store a repository declares,
the skills of the host, the credentials in pass, in the keychain of macOS and in the Secret Service of Linux,
and the access to GitHub.
`anthropic`, `zai-coding-plan`, `openai`, `opencode-console`,
`ollama-cloud` and `zai` bring a provider profile of OpenShell, one API each.

## Requirements

### Requirement: The README of a bundled plugin

Each bundled plugin SHALL have a README that describes what it needs on the host and in the sandbox,
and what it declares.

#### Scenario: Needs and declarations

- **WHEN** someone reads the README of a bundled plugin
- **THEN** it describes what the plugin needs on the host and in the sandbox, and what it declares

### Requirement: The Docker driver plugin

The `docker` plugin SHALL call `oshbx_driver docker` and define what's Docker's alone:
the build arguments of BuildKit and the question of its `diagnose` hook.
Through what oshbx provides for a named compute driver, it SHALL build local image chains with Docker,
manage Docker volumes and `--driver-config-json` mounts,
and check the Docker daemon and sandbox image in `oshbx diagnose`.

#### Scenario: Optional Docker driver

- **WHEN** `plugins/docker` isn't on and `config` sets `from=` or `template=`
- **THEN** oshbx creates and runs sandboxes without invoking `docker` or passing `--driver-config-json`

### Requirement: The mise layer

The mise plugin SHALL bring a layer with `mise` and `/etc/profile.d/mise.sh`,
and an `image_built` check that runs `mise --version` in the final image.

#### Scenario: The check

- **WHEN** oshbx builds the final image with the plugin on
- **THEN** `mise --version` ran in it, with no network

### Requirement: The tools of a repository

When the repository has a mise config
(`mise.toml`, `.mise.toml`, `.mise/config.toml` or `.config/mise.toml`),
each push SHALL run `mise trust && mise install` in the sandbox.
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
goes to `/sandbox/openspec-store-ID` in the sandbox, directly below the home, where it can't move.

#### Scenario: A declared store

- **WHEN** a repository declares a store and `oshbx push` runs
- **THEN** oshbx pushes the store to `/sandbox/openspec-store-ID`, and the plugin registers it in the sandbox

#### Scenario: A repository with specs of its own

- **WHEN** a repository's `openspec/config.yaml` has no `store:`
- **THEN** the plugin doesn't declare an extra checkout for it

### Requirement: The openspec configuration goes in

After each push the openspec plugin SHALL remove `/sandbox/.config/openspec`
and copy the host's `${XDG_CONFIG_HOME:-$HOME/.config}/openspec` there, following links.
After the push of every checkout, it SHALL register each store in the sandbox under the id the repository declares,
with the confirmation the command needs, since the sandbox has no terminal to answer.
A failure is a warning.

#### Scenario: The configuration of the host

- **WHEN** the host has an openspec configuration and a push runs
- **THEN** a copy of it's in the sandbox, and a file the agent planted there before no longer exists

#### Scenario: A store without identity metadata

- **WHEN** a repository declares a store that ignores `.openspec-store/` on the host, and a push runs
- **THEN** the sandbox has no `.openspec-store/store.yaml` for that store,
  and the plugin registers it there with `--id` set to the id the repository declares, and with `--yes`

### Requirement: A repository chooses its stores

A repository SHALL choose the stores to sync by the `store:` id in its `openspec/config.yaml`,
and the edits of the agent to that store SHALL come back into the checkout of the host.
The README SHALL say to open a repository with oshbx when it's trusted with that, and at no other time.

#### Scenario: The README says so

- **WHEN** someone reads the README of the openspec plugin
- **THEN** it says that a repository chooses the stores to sync, and to open a repository when it's trusted with that,
  and at no other time

### Requirement: The credentials in pass

The pass plugin SHALL give, in its `secret` hook, each credential the other plugins leave alone:
the entry `openshell/NAME` of the password store, at `$PASSWORD_STORE_DIR` or `$HOME/.password-store`.
It's asked last.

#### Scenario: An entry for the pass plugin

- **WHEN** a profile gives a credential that the other plugins leave alone and the entry exists
- **THEN** its value comes from `pass show openshell/NAME`

#### Scenario: A missing entry

- **WHEN** the entry doesn't exist
- **THEN** the setup stops and names `pass insert openshell/NAME`

#### Scenario: pass can't show it

- **WHEN** `pass show` fails
- **THEN** the setup stops and says that `pass` can't show the entry

### Requirement: The credentials in the keychain

The keychain-macos plugin SHALL give, in its `secret` hook, each credential the other plugins leave alone:
the generic password of service `openshell` and account `NAME` in the keychain of macOS.
Where `security` isn't on PATH, the hook SHALL return 1, and oshbx asks the next plugin.

#### Scenario: An entry for the keychain-macos plugin

- **WHEN** a profile gives a credential that the other plugins leave alone and the keychain has the entry
- **THEN** its value comes from `security find-generic-password -s openshell -a NAME -w`

#### Scenario: The tool is missing

- **WHEN** `security` isn't on PATH and a plugin after it has a `secret` hook
- **THEN** the keychain-macos plugin returns 1, and oshbx asks that plugin

#### Scenario: A missing entry

- **WHEN** the keychain doesn't have the entry
- **THEN** the setup stops and names `security add-generic-password -U -s openshell -a NAME -w`

#### Scenario: The keychain can't show it

- **WHEN** `security` fails for another reason, as when the user denies access to the keychain
- **THEN** the setup stops and says that the keychain can't show the entry

### Requirement: The credentials in the Secret Service

The secret-service-linux plugin SHALL give, in its `secret` hook, each credential the other plugins leave alone:
the secret with the attributes `service=openshell` and `username=NAME` in the Secret Service.
Where `secret-tool` isn't on PATH, the setup SHALL stop and say which package has the tool.

#### Scenario: An entry for the secret-service-linux plugin

- **WHEN** a profile gives a credential that the other plugins leave alone and the Secret Service has the entry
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

The `podman` plugin SHALL call `oshbx_driver podman` and define what's Podman's alone:
the question of its `diagnose` hook.
Through what oshbx provides for a named compute driver, it SHALL build local image chains with Podman,
manage Podman volumes and `--driver-config-json` mounts keyed `podman`,
and check Podman and the sandbox image in `oshbx diagnose`.

#### Scenario: Podman instead of Docker

- **WHEN** `plugins/podman` is on, `plugins/docker` isn't, and a session starts
- **THEN** oshbx builds the image chain, prepares the volumes and creates the sandbox through `podman`,
  and passes a driver configuration keyed `podman`

#### Scenario: Docker and Podman on

- **WHEN** `plugins/docker` and `plugins/podman` are both on
- **THEN** oshbx stops and names the two

### Requirement: The profile of the Anthropic API

The `anthropic` plugin SHALL hold a `profile.yaml` that gives the `claude`
and `opencode` binaries the key of the Anthropic API the way Claude Code sends one:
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

The `openai` plugin SHALL hold a `profile.yaml`
that gives the `opencode` binary the key of the OpenAI API through the variable `OPENAI_API_KEY`,
as `auth_style: bearer` for the `authorization` header.
Its endpoint SHALL be `api.openai.com` with no `path`, because that host serves that API alone.
The profile SHALL name that variable and SHALL NOT contain a value of it.
The plugin SHALL hold `README.md` and nothing else.

#### Scenario: The profile matches the binary

- **WHEN** someone reads `plugins/openai/profile.yaml`
- **THEN** it declares `OPENAI_API_KEY` as `auth_style: bearer` for the `authorization` header,
  and `api.openai.com` with no `path` for `/usr/local/bin/opencode`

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
that gives the `opencode` binary the key of the Z.ai API outside the coding plan through the variable `ZAI_API_KEY`,
as `auth_style: bearer` for the `authorization` header.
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

- **WHEN** the plugin was on at the last `oshbx setup`, is off now and another profile is on, and `oshbx` runs
- **THEN** the session stops and says to run `oshbx setup`,
  and the sandbox oshbx makes after that doesn't get a provider of GitHub

#### Scenario: The profile matches the binaries

- **WHEN** someone reads `plugins/github/profile.yaml`
- **THEN** it declares `GH_TOKEN` as `auth_style: bearer` for the `authorization` header,
  `api.github.com` and `github.com` for `/usr/bin/gh` and `/usr/bin/git`, and the file has no value of the token

#### Scenario: Nothing else

- **WHEN** someone reads `plugins/github`
- **THEN** it has `image/Dockerfile`, `image/profile.sh`, `profile.yaml`, `plugin.sh` and `README.md` alone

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
