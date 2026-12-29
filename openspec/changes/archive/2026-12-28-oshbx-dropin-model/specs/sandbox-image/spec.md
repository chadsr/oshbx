# Spec Delta

## MODIFIED Requirements

### Requirement: The chain of layers

oshbx SHALL build the sandbox image as a chain.
The base comes first.
Then a layer for the drop-in directory of the base when it holds an `image/` directory.
Then, for every plugin that is on and has an `image/` directory, in load order, as `plugin-api` says, its layer.
Right after it comes a layer for the drop-in directory of that plugin when it holds an `image/` directory.
The final tag SHALL be `oshbx-sandbox`.

#### Scenario: Plugins in name order

- **WHEN** the plugins `claude` with a layer, `mise` with a layer, `opencode` with a layer and `pass` without one are on
- **THEN** the chain is base, `claude`, `mise`, `opencode`, and its result is `oshbx-sandbox`

#### Scenario: A layer of the base's drop-ins

- **WHEN** `bases/alpine.d` holds `image/Dockerfile`,
  and the plugins `claude` with a layer and `pass` without one are on
- **THEN** the chain is base, the layer of `alpine.d`, `claude`

#### Scenario: A layer of a plugin's drop-ins

- **WHEN** the drop-in directory of `claude` holds `image/Dockerfile` and the plugin `mise` has a layer
- **THEN** the chain is base, `claude`, the layer of its drop-in directory, `mise`

## ADDED Requirements

### Requirement: A drop-in directory of the base

The `bases/` of the configuration folder MAY hold `<base>.d/`.
That is the drop-in directory of the base that `base=` names, or of `alpine` when `config` has no `base=` line.
It has an `image/` directory with a `Dockerfile`, and `*.yaml` files with network rules.
It SHALL be no base: the bases oshbx names SHALL leave it out.
A drop-in directory whose name is no base SHALL make oshbx warn once.
The warning gives the directory and the fix: rename it to `<base>.d` or remove it.

#### Scenario: Left out of the bases

- **WHEN** `config` holds `base=alpin` and the `bases/` of the configuration folder holds `alpine.d`
- **THEN** the remedy names `alpine` alone

#### Scenario: A name that is no base

- **WHEN** the `bases/` of the configuration folder holds `debuan.d` with a file
- **THEN** oshbx warns once that `debuan.d` is not the drop-in directory of a base, and says to rename it or remove it

#### Scenario: No Dockerfile

- **WHEN** `bases/alpine.d` holds an `image/` directory without a `Dockerfile`
- **THEN** oshbx stops before anything runs, names the directory and says to add one or remove the directory

#### Scenario: A file changed

- **WHEN** a file of the layer of `alpine.d` changed since oshbx built the image
- **THEN** the next start builds the chain again
