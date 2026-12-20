# Spec Delta

## ADDED Requirements

### Requirement: The credential hook

For each credential a profile's `env_vars` names,
oshbx SHALL ask the `credential` hook of the default credential plugin alone.
Exit 0 prints the value, 1 means the plugin gives none, 2 means “this plugin” after the hook printed the remedy.
Any other status stops the setup.
The value is one line that isn't empty.

#### Scenario: The default plugin gives the credential

- **WHEN** the credential plugins `pass` and `keychain-macos` are on, `credential=pass`, and a profile has a credential
- **THEN** the value comes from `pass`, and `keychain-macos` isn't asked

#### Scenario: No plugin gives it

- **WHEN** the `credential` hook of the default plugin exits with 1
- **THEN** the setup stops and gives the credential, the profile and the plugin, and says to set another default

#### Scenario: A hook stops on it

- **WHEN** the `credential` hook of the default plugin exits with 3
- **THEN** the setup stops and names the plugin and the credential

#### Scenario: A hook gives an empty value or more than one line

- **WHEN** the `credential` hook of the default plugin exits with 0 and gives an empty value,
  or one with more than one line
- **THEN** the setup stops and names the plugin and the credential

### Requirement: Credential plugins without a default

When two or more credential plugins are on and `credential=` names none,
`oshbx setup` SHALL stop at the first credential it needs.
It SHALL name them and say to set a default or turn one off, and ask none of them.

#### Scenario: The Keychain and pass

- **WHEN** the credential plugins `keychain-macos` and `pass` are on, `config` names neither,
  and `oshbx setup` reaches the first credential a profile names
- **THEN** the setup stops before it asks any plugin, names `keychain-macos` and `pass`,
  and says to run `oshbx plugins credential default NAME` or `oshbx plugins disable NAME`

## MODIFIED Requirements

### Requirement: The profiles

The profiles SHALL be every `*.yaml` in `${XDG_CONFIG_HOME:-$HOME/.config}/openshell/profiles/`
and the `profile.yaml` of each plugin that is on.
With none, oshbx SHALL stop, give the directory and say to turn on a plugin that brings one. oshbx SHALL read an `id:`
or `env_vars:` value that YAML quotes without its quotes. oshbx SHALL read `env_vars:` as an inline list and
as a block list, which `openshell profile export` writes.

#### Scenario: No profile

- **WHEN** the profiles directory is empty and no plugin that is on brings a profile
- **THEN** `oshbx setup` stops, names the directory and says to run `oshbx plugins enable <provider>`

#### Scenario: A quoted id

- **WHEN** a profile writes its id as `id: "one"`
- **THEN** `oshbx setup` imports and creates the provider `one`, as with an unquoted id

#### Scenario: A block list

- **WHEN** a profile writes its variables as a block list
- **THEN** `oshbx setup` asks for each of them and stores the provider with its credentials, as with an inline list`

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

## REMOVED Requirements

### Requirement: The credential protocol

**Reason**: Its scenario asks two plugins for one credential.
One default plugin is asked now.
**Migration**: None.
`The credential hook` says it.

### Requirement: A plugin that declares a credential comes first

**Reason**: One credential plugin is asked, the default.
No order among plugins decides the answer.
**Migration**: None.
