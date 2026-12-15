# Spec Delta

## ADDED Requirements

### Requirement: Superseded images are removed

When a command that built the chain or checked that it is current ends, and when `oshbx prune` runs,
oshbx SHALL remove every tag of `oshbx-base` but the one with the base's current hash,
and every image without a tag that carries the label `oshbx.inputs`, which are the final images of former chains.

#### Scenario: After a build

- **WHEN** a command built a new final image and replaced the sandbox that ran from the previous one
- **THEN** the previous final image is removed when the command ends, the base's tag stays,
  and the command prints nothing about it

#### Scenario: The base changed

- **WHEN** a file of the base changed and the chain was built again
- **THEN** the tag of the former base is removed when the command ends

#### Scenario: oshbx prune

- **WHEN** `oshbx prune` runs and the tag of a former base or the final image of a former chain is there
- **THEN** they are removed, and oshbx names each of them

### Requirement: An image a sandbox still runs from stays

oshbx SHALL leave an image that a sandbox still runs from, and SHALL remove it once that sandbox is gone.

#### Scenario: A sandbox still runs from it

- **WHEN** a command ends while a sandbox still runs from the previous final image
- **THEN** that image stays, and `oshbx prune` removes it once that sandbox is gone

### Requirement: No image is removed with a prebuilt source

With `from=` or `template=` in `config`, oshbx SHALL remove no image.

#### Scenario: A prebuilt source

- **WHEN** `config` holds `from=` or `template=` and `oshbx prune` runs
- **THEN** no image is removed
