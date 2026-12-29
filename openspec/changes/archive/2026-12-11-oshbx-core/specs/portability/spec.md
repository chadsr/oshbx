# portability Specification (Delta)

## Purpose

Which interpreter each part of oshbx needs.
The host side is bash, and the sandbox side and the image layers are POSIX sh.
That way the same sandbox code runs on a base of any distribution.

## ADDED Requirements

### Requirement: The host side is bash

The entry point and the code oshbx sources on the host SHALL be bash 4.4 or newer.
The entry point SHALL start with `#!/usr/bin/env bash`, which takes the first bash on PATH,
and each sourced file with `# shellcheck shell=bash`.

#### Scenario: The lint reads it as bash

- **WHEN** shellcheck runs over the host side
- **THEN** it reads every file as bash without an error

### Requirement: The sandbox side is POSIX sh

The text oshbx sends to the sandbox, its own and the `sandbox.sh` of every agent and plugin, SHALL be POSIX sh.
It SHALL parse under `sh -n` where `/bin/sh` is dash, and run under busybox ash, the `sh` of the base.

#### Scenario: Parsed as sh

- **WHEN** `sh -n` parses the assembled text of a sandbox call
- **THEN** it parses without error

#### Scenario: Ash

- **WHEN** the sandbox side runs on the `alpine` base
- **THEN** it runs under busybox ash

### Requirement: The image layers are POSIX sh

The `RUN` lines and the helper scripts of a base or a layer SHALL be POSIX sh.
`/bin/sh` is ash on Alpine and may be dash on a base of the user's own.

#### Scenario: A bashism in a layer

- **WHEN** a `RUN` line of a layer uses a bashism
- **THEN** the lint of the repository fails

### Requirement: The tests are bash

Test files and mocks SHALL use `#!/usr/bin/env bash`, since bats needs bash.

#### Scenario: A test file

- **WHEN** someone adds a test file or a mock
- **THEN** it starts with `#!/usr/bin/env bash`

### Requirement: Every executable says its interpreter

Every executable file SHALL have a shebang on its first line.
That line says which shell or interpreter runs the file.

#### Scenario: An executable without one

- **WHEN** someone adds an executable file without a shebang
- **THEN** the lint fails

### Requirement: What oshbx needs on the host

The README SHALL state what oshbx needs on the host.
That is Linux with GNU coreutils and findutils, bash 4.4 or newer, util-linux for `flock`, git 2.38 or newer,
`jq` and Docker.
It also needs the `openshell` command with its gateway, and `allow_driver_config = true` in the gateway's configuration.

#### Scenario: The requirements in the README

- **WHEN** someone reads the requirements in the README
- **THEN** each of these appears by name
