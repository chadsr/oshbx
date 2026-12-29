# Spec Delta

## ADDED Requirements

### Requirement: The host side runs on busybox

The host side SHALL run where coreutils, findutils and `flock` are busybox's, as on Alpine,
and the tests SHALL run on such a host in CI.

#### Scenario: Tested on busybox

- **WHEN** the tests run on a host whose coreutils, findutils and `flock` are busybox's
- **THEN** they pass

## MODIFIED Requirements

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

### Requirement: What oshbx needs on the host

The README SHALL state what oshbx needs on the host.
One need is Linux, with coreutils and findutils from GNU or busybox.
Bash 4.4 or newer is another, with `flock` from util-linux or busybox and git 2.38 or newer.
`jq` and the `openshell` command with its gateway are needed too.
A user of `plugins/docker` also needs Docker and `allow_driver_config = true` in the configuration of the gateway.

#### Scenario: The requirements in the README

- **WHEN** someone reads the requirements in the README
- **THEN** the README lists each of these
