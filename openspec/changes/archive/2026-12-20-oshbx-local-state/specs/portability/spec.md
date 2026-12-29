# Spec Delta

## MODIFIED Requirements

### Requirement: What oshbx needs on the host

The README SHALL state what oshbx needs on the host.
That's Linux on x86_64 or aarch64, with coreutils and findutils from GNU or busybox,
or macOS on Apple Silicon with Docker Desktop.
It's also bash 4.4 or newer, `flock` from util-linux, busybox or Homebrew, git 2.38 or newer and `jq`.
The `openshell` command is needed too, with its gateway.
With `plugins/docker` comes Docker as well.
A plugin that mounts needs `allow_driver_config = true` in the gateway.
The README SHALL say that Intel Macs aren't supported.

#### Scenario: The requirements in the README

- **WHEN** someone reads the requirements in the README
- **THEN** the README lists each of these

#### Scenario: A plugin that mounts

- **WHEN** someone reads the requirements in the README
- **THEN** it ties `allow_driver_config = true` to the plugins that mount a volume, and it says what that switch opens
