# portability Specification

## Purpose

Which interpreter each part of oshbx needs.
The host side is bash, and the sandbox side and the image layers are POSIX sh,
so that the same sandbox code runs on a base of any distribution.

## Requirements

### Requirement: The host side is bash

The entry point and the code oshbx sources on the host SHALL be bash 4.4 or newer.
The entry point SHALL start with `#!/usr/bin/env bash`, which takes the first bash on PATH,
and each sourced file with `# shellcheck shell=bash`.
Under a bash older than 4.4, the entry point SHALL stop with a message that gives the version it needs.

#### Scenario: The lint reads it as bash

- **WHEN** shellcheck runs over the host side
- **THEN** it reads every file as bash without an error

#### Scenario: An old bash

- **WHEN** oshbx starts under a bash older than 4.4
- **THEN** it stops before it reads its libraries, and the message names bash 4.4 or newer

### Requirement: The sandbox side is POSIX sh

The text oshbx sends to the sandbox, its own and the `sandbox.sh` of every agent and plugin, SHALL be POSIX sh.
It SHALL parse under `sh -n` where `/bin/sh` is dash, and run under busybox ash, the `sh` of the base.
The lint SHALL read it as busybox ash as well as `sh`.

#### Scenario: Parsed as sh

- **WHEN** `sh -n` parses the assembled text of a sandbox call
- **THEN** it parses without error

#### Scenario: Ash

- **WHEN** the sandbox side runs on the `alpine` base
- **THEN** it runs under busybox ash

#### Scenario: Read as ash

- **WHEN** shellcheck runs over the sandbox side as busybox ash
- **THEN** it finishes without an error

### Requirement: The image layers are POSIX sh

The `RUN` lines and the helper scripts of a base or a layer SHALL be POSIX sh,
since `/bin/sh` is ash on Alpine and may be dash on a base of the user's own.

#### Scenario: A bashism in a layer

- **WHEN** a `RUN` line of a layer uses a bashism
- **THEN** the lint of the repository fails

### Requirement: The tests are bash

Test files and mocks SHALL use `#!/usr/bin/env bash`, since bats needs bash.

#### Scenario: A test file

- **WHEN** someone adds a test file or a mock
- **THEN** it starts with `#!/usr/bin/env bash`

### Requirement: Every executable says its interpreter

Every executable file SHALL have a shebang.

#### Scenario: An executable without one

- **WHEN** someone adds an executable file without a shebang
- **THEN** the lint fails

### Requirement: What oshbx needs on the host

The README SHALL state what oshbx needs on the host.
That is Linux on x86_64 or aarch64, with coreutils and findutils from GNU or busybox,
or macOS on Apple Silicon with Docker Desktop.
It is also bash 4.4 or newer, `flock` from util-linux, busybox or Homebrew, git 2.38 or newer, `jq`,
the `openshell` command with its gateway, and
(when using `plugins/docker`) Docker and `allow_driver_config = true` in the configuration of the gateway.
The README SHALL say that Intel Macs are not supported.

#### Scenario: The requirements in the README

- **WHEN** someone reads the requirements in the README
- **THEN** the README lists each of these

### Requirement: The host side runs on busybox

The host side SHALL run where coreutils, findutils and `flock` are busybox's, as on Alpine,
and the tests SHALL run on such a host in CI.

#### Scenario: Tested on busybox

- **WHEN** the tests run on a host whose coreutils, findutils and `flock` are busybox's
- **THEN** they pass

### Requirement: The host side runs on macOS

The host side SHALL run on macOS on Apple Silicon with the tools of macOS,
with Docker Desktop as the compute driver of `plugins/docker`, needing nothing from Homebrew but `bash`,
`flock` and `jq`.
The tests SHALL run on such a host in CI.

#### Scenario: Tested on macOS

- **WHEN** the tests run on macOS on Apple Silicon, with nothing installed from Homebrew but `bash`, `flock`,
  `jq` and what runs the tests
- **THEN** they pass
