# portability Specification

## Purpose

Which interpreter each part of oshbx needs.
The host side is bash, and the sandbox side and the image layers are POSIX sh.
That way the same sandbox code runs on a base of any distribution.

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

### Requirement: The image layers are POSIX sh

The `RUN` lines and the helper scripts of a base or a layer SHALL be POSIX sh.
`/bin/sh` is ash on Alpine and may be dash on a base of the user's own.
The lint SHALL parse the helper scripts with `sh -n`.

#### Scenario: A bashism in a layer

- **WHEN** a `RUN` line of a layer uses a bashism
- **THEN** the lint of the repository fails

#### Scenario: A helper script that dash refuses

- **WHEN** a helper script of a base or a layer has a syntax that dash refuses
- **THEN** the lint fails

### Requirement: The tests are bash

Test files and mocks SHALL use `#!/usr/bin/env bash`, since bats needs bash.

#### Scenario: A test file

- **WHEN** someone adds a test file or a mock
- **THEN** it starts with `#!/usr/bin/env bash`

### Requirement: Every executable says its interpreter

Every executable file SHALL have a shebang on its first line.
The shebang says which shell runs the file.

#### Scenario: An executable without one

- **WHEN** someone adds an executable file without a shebang
- **THEN** the lint fails

### Requirement: What oshbx needs on the host

The README SHALL state what the host needs.
That's Linux on x86_64 or aarch64, with coreutils and findutils from GNU or busybox,
or macOS on Apple Silicon with Docker Desktop.
It's also bash 4.4 or newer, `flock` from util-linux, busybox or Homebrew, git 2.38 or newer and `jq`.
It also takes the `openshell` command with its gateway, and Docker with `plugins/docker`.
A plugin that mounts needs `allow_driver_config = true` in the gateway.
The README SHALL say that Intel Macs aren't supported.

#### Scenario: The requirements in the README

- **WHEN** someone reads the requirements in the README
- **THEN** the README lists each of these

#### Scenario: A plugin that mounts

- **WHEN** someone reads the requirements in the README
- **THEN** it ties `allow_driver_config = true` to the plugins that mount a volume, and it says what that switch opens

### Requirement: The host side runs on busybox

The host side SHALL run where coreutils, findutils and `flock` are busybox's, as on Alpine,
and the tests SHALL run on such a host in CI.

#### Scenario: Tested on busybox

- **WHEN** the tests run on a host whose coreutils, findutils and `flock` are busybox's
- **THEN** they pass

### Requirement: The host side runs on macOS

The host side SHALL run on macOS on Apple Silicon with the tools of macOS,
with Docker Desktop as the compute driver of `plugins/docker`.
It needs nothing from Homebrew but `bash`, `flock` and `jq`.
The tests SHALL run on such a host in CI.

#### Scenario: Tested on macOS

- **WHEN** the tests run on macOS on Apple Silicon, with nothing installed from Homebrew but `bash`, `flock`,
  `jq` and what runs the tests
- **THEN** they pass

#### Scenario: A wc that pads its counts

- **WHEN** the `wc` of the host pads its counts, as on macOS, and a plugin persists a directory
- **THEN** a pull saves the directory, and an emptied one is seen as empty

### Requirement: The lint reports the options that macOS lacks

The lint SHALL report every option of a command that the tools of GNU answer and the tools of macOS refuse.
It SHALL do so in the host side and in the `run:` scripts of the jobs of the workflow that run on macOS.

#### Scenario: A flag macOS lacks

- **WHEN** a file of the host side calls `sed -i` without a suffix, `date -d`, `stat -c` or `grep -P`
- **THEN** the lint of the repository fails

#### Scenario: A flag in a job on macOS

- **WHEN** a job of the workflow that runs on macOS calls one of these at `run:`
- **THEN** the lint of the repository fails

#### Scenario: A fallback

- **WHEN** a file of the host side calls the same command in the form of macOS as well, as `stat -f` next to `stat -c`
- **THEN** the lint passes

### Requirement: What a sandbox needs

The README SHALL say that a sandbox needs `tar` and `zstd` for oshbx to save what the plugins persist or cache in it.
When one is missing, the save SHALL fail as a save of that kind fails.
The message SHALL name it and the two ways out.
One is to add it to the image of the sandbox.
The other is to end what the plugin persists with a drop-in of the plugin that holds `persist` alone.

#### Scenario: A sandbox without tar

- **WHEN** a plugin persists a directory, the sandbox has no `tar`, and a session ends
- **THEN** the save fails, the message names `tar` and says to add it to the image.
  It also says that a `*.conf` drop-in of the plugin holding `persist` alone ends the persist, and the last copy stays

#### Scenario: A sandbox without zstd

- **WHEN** a plugin persists a directory, the sandbox has no `zstd`, and a session ends
- **THEN** the save fails, the message names `zstd` and says to add it to the image.
  It also says that a `*.conf` drop-in of the plugin holding `persist` alone ends the persist, and the last copy stays
