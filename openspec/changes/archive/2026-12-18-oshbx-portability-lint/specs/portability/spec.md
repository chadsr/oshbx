# Spec Delta

## ADDED Requirements

### Requirement: The lint reports the options that macOS lacks

The lint SHALL report every option of a command that the tools of GNU answer and the tools of macOS refuse.
That goes for the host side and for the `run:` scripts of the jobs of the workflow that run on macOS.

#### Scenario: A flag macOS lacks

- **WHEN** a file of the host side calls `sed -i` without a suffix, `date -d`, `stat -c` or `grep -P`
- **THEN** the lint of the repository fails

#### Scenario: A flag in a job on macOS

- **WHEN** a job of the workflow that runs on macOS calls one of these at `run:`
- **THEN** the lint of the repository fails

#### Scenario: A fallback

- **WHEN** a file of the host side calls the same command in the form of macOS as well, as `stat -f` next to `stat -c`
- **THEN** the lint passes

## MODIFIED Requirements

### Requirement: The sandbox side is POSIX sh

The text oshbx sends to the sandbox, its own and the `sandbox.sh` of every agent and plugin, SHALL be POSIX sh.
It SHALL parse under `sh -n` where `/bin/sh` is dash, and run under busybox ash, the `sh` of the base.
The lint SHALL read it as busybox ash as well as `sh`, and SHALL parse it with `sh -n`.

#### Scenario: Parsed as sh

- **WHEN** `sh -n` parses the assembled text of a sandbox call
- **THEN** it parses without error

#### Scenario: Parsed by the lint

- **WHEN** the lint runs where `/bin/sh` is dash
- **THEN** `sh -n` parses the `sandbox.sh` of oshbx, of each agent, and of each plugin without error

#### Scenario: Ash

- **WHEN** the sandbox side runs on the `alpine` base
- **THEN** it runs under busybox ash

#### Scenario: Read as ash

- **WHEN** shellcheck runs over the sandbox side as busybox ash
- **THEN** it finishes without an error

### Requirement: The image layers are POSIX sh

The `RUN` lines and the helper scripts of a base or a layer SHALL be POSIX sh.
`/bin/sh` is ash on Alpine, and may be dash on a base of the user's own.
The lint SHALL parse the helper scripts with `sh -n`.

#### Scenario: A bashism in a layer

- **WHEN** a `RUN` line of a layer uses a bashism
- **THEN** the lint of the repository fails

#### Scenario: A helper script that dash refuses

- **WHEN** a helper script of a base or a layer has a syntax that dash refuses
- **THEN** the lint fails
