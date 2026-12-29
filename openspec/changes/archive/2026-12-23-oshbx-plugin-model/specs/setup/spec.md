# Spec Delta

## MODIFIED Requirements

### Requirement: The stamp of the last setup

oshbx SHALL store a checksum of the profiles in `profiles.sha256` of the state folder.
A session SHALL stop, before oshbx replaces the sandbox,
when a profile changed or a new one arrived since the last setup.
It SHALL also stop when there was none.
It SHALL name each profile that changed or arrived.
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

### Requirement: The profiles

The profiles SHALL be every `*.yaml` in `${XDG_CONFIG_HOME:-$HOME/.config}/openshell/profiles/`
and the `profile.yaml` of each plugin that is on.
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

#### Scenario: The plugin is off

- **WHEN** a plugin that holds a `profile.yaml` is off
- **THEN** `oshbx setup` asks OpenShell nothing about that profile

#### Scenario: A plugin turned on after a setup

- **WHEN** a plugin that brings a profile is turned on after the last `oshbx setup` and `oshbx` runs
- **THEN** the session stops before oshbx replaces the sandbox and says to run `oshbx setup`

### Requirement: The credential hook

For each credential a profile's `env_vars` names,
oshbx SHALL ask the `credential` hook of the default credential plugin alone and take its status.
Exit 0 gives the value.
Exit 1 means the plugin has no value for it.
Exit 2 means the plugin couldn't read the value and said why in what it printed.
Any other status stops the setup, which gives the plugin, the credential and the profile.
The value is one line that isn't empty.

#### Scenario: The default plugin gives the credential

- **WHEN** the credential plugins `pass` and `keychain-macos` are on, `credential=pass`, and a profile has a credential
- **THEN** the value comes from `pass`, and `keychain-macos` isn't asked

#### Scenario: No plugin gives it

- **WHEN** the `credential` hook of the default plugin exits with 1
- **THEN** the setup stops and gives the credential, the profile and the plugin, and says to store the value.
  When another credential plugin is off, it also says to turn it on and make it the default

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

A credential with `required: false` is the exception to `The credential hook`.
When the hook exits with 1, `oshbx setup` SHALL go on,
give the provider a value in its place and say that the credential is optional.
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
