# setup Specification

## Purpose

`oshbx setup` imports or updates the OpenShell profiles and the providers that contain their credentials,
so that oshbx can create a sandbox with them.

## Requirements

### Requirement: The profiles

The profiles SHALL be every `*.yaml` in `${XDG_CONFIG_HOME:-$HOME/.config}/openshell/profiles/`
and the `profile.yaml` of each plugin that is on, which is the file of its drop-in directory when it holds one.
With none, oshbx SHALL stop, give the directory and say to turn on a plugin that brings one. oshbx SHALL read an `id:`
or `env_vars:` value that YAML quotes without its quotes. oshbx SHALL read `env_vars:` as an inline list and
as a block list, which `openshell profile export` writes.

#### Scenario: No profile

- **WHEN** the profiles directory is empty and no plugin that is on brings a profile
- **THEN** `oshbx setup` stops, names the directory and says to run `oshbx plugins enable anthropic`

#### Scenario: A quoted id

- **WHEN** a profile writes its id as `id: "one"`
- **THEN** `oshbx setup` imports and creates the provider `one`, as with an unquoted id

#### Scenario: A block list

- **WHEN** a profile writes its variables as a block list
- **THEN** `oshbx setup` asks for each of them and stores the provider with its credentials, as with an inline list

#### Scenario: An example to copy

- **WHEN** someone reads the `profile.yaml` of each bundled provider plugin
- **THEN** each is a provider profile for a bundled harness, which `oshbx setup` imports once its plugin is on
- **AND** a user may copy one into a profile of their own and change its `id`, host and variables

#### Scenario: A profile of a plugin

- **WHEN** a plugin that is on holds a `profile.yaml` whose `id` OpenShell doesn't know
- **THEN** `oshbx setup` lints and imports it, as it does for a file of the profiles directory
- **AND** it asks for each credential the profile gives and creates its provider

#### Scenario: A profile replaced

- **WHEN** the drop-in directory of a plugin that is on holds a `profile.yaml` with another `id` than the plugin's
- **THEN** `oshbx setup` lints and imports the profile of the drop-in directory, and reads not the plugin's own

#### Scenario: The plugin is off

- **WHEN** a plugin that holds a `profile.yaml` is off
- **THEN** `oshbx setup` asks OpenShell nothing about that profile

#### Scenario: A plugin turned on after a setup

- **WHEN** a plugin that brings a profile is turned on after the last `oshbx setup` and `oshbx` runs
- **THEN** the session stops before oshbx replaces the sandbox and says to run `oshbx setup`

### Requirement: Import or update

`oshbx setup` SHALL lint each profile, then import it when OpenShell doesn't know it, or update it when OpenShell does.

#### Scenario: Unknown to OpenShell

- **WHEN** a profile that OpenShell doesn't know is in the profiles directory
- **THEN** `oshbx setup` imports it

#### Scenario: Known to OpenShell

- **WHEN** a profile is already imported
- **THEN** `oshbx setup` updates it with the resource version OpenShell stored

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
when a profile changed or a new one arrived since the last setup, or when there was none,
and SHALL name each profile that changed or arrived.
`oshbx plugins disable NAME` SHALL remove from `profiles.sha256` the lines of the profiles of NAME,
and write nothing when it holds none.

#### Scenario: A new profile

- **WHEN** a new profile `mine` exists since the last `oshbx setup` and `oshbx` runs
- **THEN** the session stops before oshbx replaces the sandbox with `mine` in its message,
  which says to run `oshbx setup`

#### Scenario: The same profiles

- **WHEN** the profiles are as the last `oshbx setup` stored them and `oshbx rebuild` runs
- **THEN** the rebuild goes on to create the sandbox

#### Scenario: A plugin turned off

- **WHEN** `oshbx plugins disable anthropic` runs after the last `oshbx setup`, and `oshbx` runs
- **THEN** the session doesn't stop for `oshbx setup`

#### Scenario: A plugin without a profile turned off

- **WHEN** `oshbx plugins disable mise` runs and `profiles.sha256` doesn't hold a line of a profile of `mise`
- **THEN** `profiles.sha256` is as it was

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

### Requirement: One profile an id

Two profiles SHALL NOT share an `id`.
`oshbx setup` SHALL stop before it asks OpenShell for anything, name the `id` and the files that have it,
and say how to keep one.

#### Scenario: A copy and the plugin

- **WHEN** the profiles directory holds `anthropic.yaml` and the plugin `anthropic` is on
- **THEN** `oshbx setup` stops, names `anthropic` and the two files, and calls none of OpenShell

#### Scenario: One left

- **WHEN** the copy is gone and the plugin `anthropic` is on
- **THEN** `oshbx setup` imports the profile `anthropic`

### Requirement: The credential hook

For each credential a profile's `env_vars` names, oshbx SHALL first take the value that a `credential` line gives,
as `plugin-api` says: where several lines of the plugins that are on name it, the first in load order counts.
When no line names it, oshbx SHALL ask the `credential` hook of the default credential plugin alone and take its status.
Exit 0 gives the value.
Exit 1 means the plugin has no value for it.
Exit 2 means the plugin couldn't read the value and said why in what it printed.
Any other status stops the setup, which gives the plugin, the credential and the profile.
The value is one line that isn't empty: for a file, its one line without the final newline.
A file that isn't there or is empty is no value.
One that oshbx can't read, or that has more than one line, SHALL stop the setup and print the credential and the path.

#### Scenario: The default plugin gives the credential

- **WHEN** the credential plugins `pass` and `keychain-macos` are on, `credential=pass`, and a profile has a credential
- **THEN** the value comes from `pass`, and `keychain-macos` isn't asked

#### Scenario: A line of the conf gives it

- **WHEN** a conf of a plugin that is on has `credential A_KEY ~/.config/mine/key`, the file has one line,
  and a profile names `A_KEY`
- **THEN** the value is that line, and no credential plugin is asked for it

#### Scenario: The file isn't there

- **WHEN** a `credential` line names a file that isn't there and the credential has `required: false`
- **THEN** the setup goes on as when the hook exits with 1, and says that the credential is optional

#### Scenario: More than one line

- **WHEN** the file of a `credential` line has two lines
- **THEN** the setup stops and gives the credential and the path, and no credential plugin is asked for it

#### Scenario: No plugin gives it

- **WHEN** the `credential` hook of the default plugin exits with 1
- **THEN** the setup stops and gives the credential, the profile and the plugin, and says to store the value;
  when another credential plugin is off, it also says to turn it on and make it the default

#### Scenario: A hook stops on it

- **WHEN** the `credential` hook of the default plugin exits with 3
- **THEN** the setup stops and names the plugin, the credential and the profile

#### Scenario: An entry it can't read

- **WHEN** the `credential` hook of `pass` exits with 2 because `pass show` failed
- **THEN** the setup stops, names `pass`, the credential and the profile, says to do what `pass` printed,
  and the provider keeps the value it had

#### Scenario: A hook gives an empty value or more than one line

- **WHEN** the `credential` hook of the default plugin exits with 0 and gives an empty value,
  or one with more than one line
- **THEN** the setup stops and names the plugin and the credential

### Requirement: An optional credential

A credential with `required: false` is the exception to `The credential hook`: when the hook exits with 1,
`oshbx setup` SHALL go on, give the provider a value in its place and say that the credential is optional.
Any other status than 0 and 1 SHALL stop the setup, as for any credential.

#### Scenario: An optional credential without a value

- **WHEN** a profile has a credential with `required: false`
  and the `credential` hook of the default plugin exits with 1
- **THEN** the setup goes on and the provider gets that credential with a value that isn't empty
- **AND** the output says that the credential is optional

#### Scenario: An optional credential with a value

- **WHEN** the hook gives the value of a credential with `required: false`
- **THEN** the provider gets that value, as for any credential

#### Scenario: An optional credential it can't read

- **WHEN** a profile has a credential with `required: false`
  and the `credential` hook of the default plugin exits with 2
- **THEN** the setup stops and names the plugin, the credential and the profile, and the provider keeps the value it had

### Requirement: Credential plugins without a default

When two or more credential plugins are on and `credential=` names none,
`oshbx setup` SHALL stop at the first credential it needs.
It SHALL name them and say to set a default or turn one off, and ask none of them.

#### Scenario: The Keychain and pass

- **WHEN** the credential plugins `keychain-macos` and `pass` are on, `config` names neither,
  and `oshbx setup` reaches the first credential a profile names
- **THEN** the setup stops before it asks any plugin, names `keychain-macos` and `pass`,
  and says to run `oshbx plugins credential default NAME` or `oshbx plugins disable NAME`
