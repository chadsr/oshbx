# Spec Delta

## MODIFIED Requirements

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
