# setup Specification

## Purpose

`oshbx setup`: the OpenShell profiles oshbx imports or updates, and the providers that hold their credentials,
so that a sandbox can be created with them.

## Requirements

### Requirement: The profiles

The profiles SHALL be every `*.yaml` in `${XDG_CONFIG_HOME:-$HOME/.config}/openshell/profiles/`.
With none, oshbx SHALL stop and name the directory.
An `id:` or `env_vars:` value that YAML quotes SHALL be read without its quotes.
`env_vars:` SHALL be read as an inline list and as a block list, which `openshell profile export` writes.

#### Scenario: No profile

- **WHEN** the profiles directory holds no `*.yaml`
- **THEN** `oshbx setup` stops and names the directory

#### Scenario: A quoted id

- **WHEN** a profile writes its id as `id: "one"`
- **THEN** `oshbx setup` imports and creates the provider `one`, as with an unquoted id

#### Scenario: A block list

- **WHEN** a profile writes its variables as a block list
- **THEN** `oshbx setup` asks for each of them and stores the provider with its credentials, as with an inline list

#### Scenario: An example to copy

- **WHEN** the `examples/profiles` directory of the repository is read
- **THEN** it holds a provider profile a user can copy into the profiles directory

### Requirement: Import or update

`oshbx setup` SHALL lint each profile, then import it when OpenShell does not know it, or update it when OpenShell does.

#### Scenario: Unknown to OpenShell

- **WHEN** a profile was added to the profiles directory
- **THEN** `oshbx setup` imports it

#### Scenario: Known to OpenShell

- **WHEN** a profile is already imported
- **THEN** `oshbx setup` updates it with the resource version OpenShell stored

### Requirement: The credential protocol

For each credential a profile's `env_vars` names, oshbx SHALL ask the `secret` hook of every plugin in name order.
Exit 0 prints the value, 1 is "not mine", 2 is "mine" after the remedy was printed.
Any other status stops the setup.
The first plugin that gives the credential wins.

#### Scenario: A plugin names the credential

- **WHEN** the plugins `aaa` and `pass` are on and the `secret` hook of `aaa` gives the credential
- **THEN** the value comes from `aaa`, and `pass` is not asked

#### Scenario: No plugin gives it

- **WHEN** no plugin gives a credential
- **THEN** the setup stops, and names the credential, the profile, and that a plugin that does is needed

#### Scenario: A hook stops on it

- **WHEN** the `secret` hook of a plugin exits with 3
- **THEN** the setup stops and names the plugin and the credential

### Requirement: A plugin that names a credential is asked first

A plugin that names its credentials SHALL sort before any plugin that answers for any credential,
so that it is asked first and its answer wins.

#### Scenario: The order

- **WHEN** the plugins `aaa` and `zzz` are on and `aaa` names the credential
- **THEN** `aaa` is asked before `zzz`

### Requirement: No credential on a command line

The value of a credential SHALL reach OpenShell as an environment variable that `--credential` names by name.
It SHALL never appear in the arguments of a command.

#### Scenario: A provider is created

- **WHEN** `oshbx setup` creates or updates a provider
- **THEN** no call to OpenShell carries the value in its arguments

### Requirement: Providers follow their credential

`oshbx setup` SHALL create a missing provider and update an existing one,
so that the stored copy follows a rotated credential.

#### Scenario: A rotated key

- **WHEN** the credential of a profile changed since the last setup
- **THEN** `oshbx setup` updates the provider with the new value

### Requirement: Running sandboxes apply the update

After a provider update, oshbx SHALL have every sandbox of oshbx that is Ready confirm that it applies the update.
One that does not is a warning, and the setup goes on.
A stopped sandbox gets the update when it starts.

#### Scenario: Only the running ones

- **WHEN** `oshbx setup` updates a provider and a sandbox of oshbx is stopped
- **THEN** no call asks that sandbox to confirm the update

#### Scenario: One does not apply it

- **WHEN** a running sandbox does not apply the update
- **THEN** oshbx warns and the setup goes on

#### Scenario: The update fails

- **WHEN** OpenShell fails to update a provider
- **THEN** the setup stops there

### Requirement: The stamp of the last setup

oshbx SHALL store a checksum of the profiles in `profiles.sha256` of the state folder.
A session SHALL stop, before the sandbox is replaced, when a profile changed or was added since the last setup,
or when there was none.

#### Scenario: A profile was added

- **WHEN** a profile was added since the last `oshbx setup` and `oshbx` runs
- **THEN** the session stops before the sandbox is replaced and says to run `oshbx setup`

#### Scenario: Nothing changed

- **WHEN** the profiles are as the last `oshbx setup` stored them and `oshbx rebuild` runs
- **THEN** the rebuild goes on to create the sandbox

### Requirement: A failed setup leaves no stamp

A setup that fails SHALL leave no stamp,
so that the next session asks for `oshbx setup` instead of trusting the old one.

#### Scenario: It fails halfway

- **WHEN** `oshbx setup` fails after it removed the old stamp
- **THEN** no stamp exists, and the next session says to run `oshbx setup`

### Requirement: Sandboxes of other tools are left alone

`oshbx setup`, `oshbx halt` and `oshbx prune` SHALL act only on sandboxes that carry the annotation of oshbx.

#### Scenario: A sandbox that is not ours

- **WHEN** a sandbox without the annotation of oshbx is Ready
- **THEN** `oshbx setup` does not ask it to confirm an update, `oshbx halt` does not stop it,
  and `oshbx prune` does not delete it
