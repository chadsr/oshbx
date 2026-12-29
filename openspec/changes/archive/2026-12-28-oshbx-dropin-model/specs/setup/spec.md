# Spec Delta

## MODIFIED Requirements

### Requirement: The profiles

The profiles SHALL be every `*.yaml` in `${XDG_CONFIG_HOME:-$HOME/.config}/openshell/profiles/`
and the `profile.yaml` of each plugin that is on.
That file is the one of its drop-in directory when it holds one.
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

### Requirement: The credential hook

For each credential a profile's `env_vars` names, oshbx SHALL first take the value that a `credential` line gives,
as `plugin-api` says.
Where several lines of the plugins that are on name it, the first in load order counts.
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
- **THEN** the setup stops and gives the credential, the profile and the plugin.
  It says to store the value.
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
