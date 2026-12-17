# setup Specification

## Purpose

`oshbx setup` imports or updates the OpenShell profiles and the providers that contain their credentials,
so that oshbx can create a sandbox with them.

## Requirements

### Requirement: The profiles

The profiles SHALL be every `*.yaml` in `${XDG_CONFIG_HOME:-$HOME/.config}/openshell/profiles/`.
With none, oshbx SHALL stop and give the directory. oshbx SHALL read an `id:` or `env_vars:` value
that YAML quotes without its quotes. oshbx SHALL read `env_vars:` as an inline list and as a block list,
which `openshell profile export` writes.

#### Scenario: No profile

- **WHEN** the profiles directory is empty
- **THEN** `oshbx setup` stops and names the directory

#### Scenario: A quoted id

- **WHEN** a profile writes its id as `id: "one"`
- **THEN** `oshbx setup` imports and creates the provider `one`, as with an unquoted id

#### Scenario: A block list

- **WHEN** a profile writes its variables as a block list
- **THEN** `oshbx setup` asks for each of them and stores the provider with its credentials, as with an inline list

#### Scenario: An example to copy

- **WHEN** someone reads the `examples/profiles` directory of the repository
- **THEN** it holds a provider profile for each bundled agent
- **AND** each one is a profile `oshbx setup` imports once a user copied it

### Requirement: Import or update

`oshbx setup` SHALL lint each profile, then import it when OpenShell doesn't know it, or update it when OpenShell does.

#### Scenario: Unknown to OpenShell

- **WHEN** a profile that OpenShell doesn't know is in the profiles directory
- **THEN** `oshbx setup` imports it

#### Scenario: Known to OpenShell

- **WHEN** a profile is already imported
- **THEN** `oshbx setup` updates it with the resource version OpenShell stored

### Requirement: The credential protocol

For each credential a profile's `env_vars` names, oshbx SHALL ask the `secret` hook of every plugin in name order.
Exit 0 prints the value, 1 means “not this plugin,” 2 means “this plugin” after the hook printed the remedy.
Any other status stops the setup.
The first plugin that gives the credential provides the value.

#### Scenario: A plugin gives the credential

- **WHEN** the plugins `aaa` and `pass` are on and the `secret` hook of `aaa` gives the credential
- **THEN** the value comes from `aaa`, and `pass` isn't asked

#### Scenario: No plugin gives it

- **WHEN** no plugin gives a credential
- **THEN** the setup stops and gives the credential and the profile, and it says which plugin to turn on

#### Scenario: A hook stops on it

- **WHEN** the `secret` hook of a plugin exits with 3
- **THEN** the setup stops and names the plugin and the credential

### Requirement: A plugin that declares a credential comes first

A plugin that declares its credentials SHALL sort before any plugin that answers for any credential,
so that its answer comes first.

#### Scenario: The order

- **WHEN** the plugins `aaa` and `zzz` are on and `aaa` names the credential
- **THEN** oshbx asks `aaa` before `zzz`

### Requirement: No credential on a command line

The value of a credential SHALL reach OpenShell as an environment variable that `--credential` names by name.
It SHALL never appear in the arguments of a command.

#### Scenario: Creation of a provider

- **WHEN** `oshbx setup` creates or updates a provider
- **THEN** no call to OpenShell has the value in its arguments

### Requirement: Providers follow their credential

`oshbx setup` SHALL create a missing provider and update an existing one,
so that the stored copy follows a rotated credential.

#### Scenario: A rotated key

- **WHEN** the credential of a profile changed since the last setup
- **THEN** `oshbx setup` updates the provider with the new value

### Requirement: Running sandboxes apply the update

After a provider update, every Ready sandbox of oshbx SHALL confirm that it applies the update.
When one of them fails to confirm, the setup warns and goes on.
A stopped sandbox gets the update when it starts.

#### Scenario: The running ones alone

- **WHEN** `oshbx setup` updates a provider and a sandbox of oshbx doesn't run
- **THEN** oshbx doesn't ask that sandbox to confirm the update

#### Scenario: One doesn't apply it

- **WHEN** a running sandbox doesn't apply the update
- **THEN** oshbx warns and the setup goes on

#### Scenario: The update fails

- **WHEN** OpenShell fails to update a provider
- **THEN** the setup stops there

### Requirement: The stamp of the last setup

oshbx SHALL store a checksum of the profiles in `profiles.sha256` of the state folder.
A session SHALL stop, before oshbx replaces the sandbox,
when a profile changed or a new one arrived since the last setup, or when there was none.

#### Scenario: A new profile

- **WHEN** a new profile exists since the last `oshbx setup` and `oshbx` runs
- **THEN** the session stops before oshbx replaces the sandbox and says to run `oshbx setup`

#### Scenario: The same profiles

- **WHEN** the profiles are as the last `oshbx setup` stored them and `oshbx rebuild` runs
- **THEN** the rebuild goes on to create the sandbox

### Requirement: No stamp after a failed setup

A setup that fails SHALL NOT store a stamp,
so that the next session says to run `oshbx setup` and doesn't trust the old one.

#### Scenario: It fails halfway

- **WHEN** `oshbx setup` fails after it removed the old stamp
- **THEN** no stamp exists, and the next session says to run `oshbx setup`

### Requirement: Leaving the sandboxes of other tools alone

`oshbx setup`, `oshbx halt` and `oshbx prune` SHALL act on sandboxes that have the annotation of oshbx and on no others.

#### Scenario: A sandbox that belongs to another tool

- **WHEN** a sandbox without the annotation of oshbx is Ready
- **THEN** `oshbx setup` doesn't ask it to confirm an update, `oshbx halt` doesn't stop it,
  and `oshbx prune` doesn't delete it
