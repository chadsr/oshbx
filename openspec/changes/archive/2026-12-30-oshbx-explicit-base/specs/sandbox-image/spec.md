# sandbox-image Specification (Delta)

## MODIFIED Requirements

### Requirement: The base

oshbx SHALL bundle one base, `alpine`, and SHALL build on it when `config` has no `base=` line.
`base=` in `config` SHALL resolve from `${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/bases/` first
and fall back to the repository's bundled `bases/`.
A base in the `bases/` of the configuration folder SHALL be built only when `base=` names it.

#### Scenario: The default

- **WHEN** `config` has no `base=` line
- **THEN** oshbx builds the sandbox image on `alpine`

#### Scenario: A directory of the default base

- **WHEN** `config` has no `base=` line and the `bases/` of the configuration folder holds `alpine`
- **THEN** oshbx builds the sandbox image on the bundled `alpine`, and nothing of that directory is in the image

#### Scenario: Another base

- **WHEN** `config` holds `base=` with the name of another base in `bases/`
- **THEN** oshbx builds the sandbox image on that base

#### Scenario: The base that `base=` names

- **WHEN** `config` holds `base=alpine` and the `bases/` of the configuration folder holds `alpine`
- **THEN** oshbx builds the sandbox image on that `alpine`

#### Scenario: A link whose target is gone

- **WHEN** `config` holds `base=alpine`
  and `bases/alpine` of the configuration folder is a link whose target doesn't exist
- **THEN** oshbx stops and names the link and its target

## ADDED Requirements

### Requirement: The drop-ins of the base that are no drop-ins

The drop-in directory of the base SHALL hold `*.yaml` files and an `image/` directory alone.
Any other entry in it SHALL stop oshbx before anything runs. oshbx SHALL name the entry
and say what a drop-in of the base is.

#### Scenario: A file that is no drop-in

- **WHEN** `bases/alpine.d` holds a `README.md`, or a file that ends in `.yml`
- **THEN** oshbx stops before anything runs with an `ERROR` line that gives the file and its fix:
  rename it to end in `.yaml`, or remove it

#### Scenario: A directory that ends in .yaml

- **WHEN** `bases/alpine.d/x.yaml` is a directory
- **THEN** oshbx stops before anything runs with an `ERROR` line that gives the directory, and no shell error
