# Spec Delta

## ADDED Requirements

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
