# Spec Delta

## MODIFIED Requirements

### Requirement: The sandbox side is POSIX sh

The text oshbx sends to the sandbox, its own and the `sandbox.sh` of every plugin, SHALL be POSIX sh.
It SHALL parse under `sh -n` where `/bin/sh` is dash, and run under busybox ash, the `sh` of the base.
The lint SHALL read it as busybox ash as well as `sh`, and SHALL parse it with `sh -n`.

#### Scenario: Parsed as sh

- **WHEN** `sh -n` parses the assembled text of a sandbox call
- **THEN** it parses without error

#### Scenario: Parsed by the lint

- **WHEN** the lint runs where `/bin/sh` is dash
- **THEN** `sh -n` parses the `sandbox.sh` of oshbx and of each plugin without error

#### Scenario: Ash

- **WHEN** the sandbox side runs on the `alpine` base
- **THEN** it runs under busybox ash

#### Scenario: Read as ash

- **WHEN** shellcheck runs over the sandbox side as busybox ash
- **THEN** it finishes without an error
