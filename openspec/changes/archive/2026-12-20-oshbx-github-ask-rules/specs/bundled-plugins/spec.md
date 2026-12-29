# Spec Delta

## ADDED Requirements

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

## MODIFIED Requirements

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
- **THEN** it has `image/Dockerfile`, `image/profile.sh`, `profile.yaml`, `plugin.sh` and `README.md` alone,
  and under `image/` the three files of its ask rules
