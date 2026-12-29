# Spec Delta

## ADDED Requirements

### Requirement: Removal of superseded images

When a command that built the chain or checked that it's current ends, oshbx SHALL remove old images.
`oshbx prune` SHALL do the same.
The removal takes every tag of `oshbx-base` but the one with the base's current hash.
It also takes every untagged image with the label `oshbx.inputs`.
Those are the final images of former chains.

#### Scenario: After a build

- **WHEN** a command built a new final image and replaced the sandbox that ran from the previous one
- **THEN** oshbx removes the previous final image when the command ends, the base's tag stays,
  and the command prints nothing about it

#### Scenario: The base changed

- **WHEN** a file of the base changed and oshbx built the chain again
- **THEN** oshbx removes the tag of the former base when the command ends

#### Scenario: oshbx prune

- **WHEN** `oshbx prune` runs and the tag of a former base or the final image of a former chain is there
- **THEN** oshbx removes them and prints each one

### Requirement: An image a sandbox still runs from stays

oshbx SHALL leave an image that a sandbox still runs from, and SHALL remove it once that sandbox no longer exists.

#### Scenario: A sandbox still runs from it

- **WHEN** a command ends while a sandbox still runs from the previous final image
- **THEN** that image stays, and `oshbx prune` removes it once that sandbox no longer exists

### Requirement: Prebuilt sources keep their images

With `from=` or `template=` in `config`, oshbx SHALL leave every image alone.

#### Scenario: A prebuilt source

- **WHEN** `config` holds `from=` or `template=` and `oshbx prune` runs
- **THEN** the images stay as they are
