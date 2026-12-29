# Spec Delta

## ADDED Requirements

### Requirement: The host side runs on macOS

The host side SHALL run on macOS on Apple Silicon with the tools of macOS,
with Docker Desktop as the compute driver of `plugins/docker`.
It SHALL need from Homebrew only `bash`, `flock` and `jq`.
The tests SHALL run on such a host in CI.

#### Scenario: Tested on macOS

- **WHEN** the tests run on macOS on Apple Silicon, with nothing installed from Homebrew but `bash`, `flock`,
  `jq` and what runs the tests
- **THEN** they pass

## MODIFIED Requirements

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

### Requirement: What oshbx needs on the host

The README SHALL state what oshbx needs on the host.
That is Linux on x86_64 or aarch64, with coreutils and findutils from GNU or busybox,
or macOS on Apple Silicon with Docker Desktop.
It is also bash 4.4 or newer, `flock` from util-linux, busybox or Homebrew, git 2.38 or newer, `jq`,
the `openshell` command with its gateway.
A user of `plugins/docker` also needs Docker and `allow_driver_config = true` in the configuration of the gateway.
The README SHALL say that Intel Macs are not supported.

#### Scenario: The requirements in the README

- **WHEN** someone reads the requirements in the README
- **THEN** the README lists each of these
