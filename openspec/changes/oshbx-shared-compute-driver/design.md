# Design

## Context

See proposal.md for why.
What shapes the approach:

- The core reaches a driver through 13 `driver_*` hooks and `driver_has`/`driver_call` alone,
  the exit trap of `oshbx` included.
  A test fails when a core file names `docker`.
- `plugins/docker/plugin.sh` is 21 functions in 264 lines.
  Four never call Docker: the mounts JSON, the marker fragment, the create args and the hook of prune that logs.
  The others mix an algorithm with a call of the `docker` command.
- Plugins share one shell with the core.
  A declaration can define functions, and what `plugin.sh` defines later replaces what it defined earlier.
- OpenShell keys `--driver-config-json` by its compute driver: `{"docker":...}` in oshbx,
  `{"kubernetes":...}` in its guide.
  It lets a driver take that flag only with `allow_driver_config = true`.
- Podman speaks the command line of Docker for everything the plugin calls, as far as reading goes: `build`,
  `image inspect`, `image ls`, `image rm`, `run`, `volume create`, `volume inspect`, `volume rm`,
  `volume ls` and `info`.
- The Docker mock records every call as `docker <arguments>`,
  and the cases of `sandbox-image` and `sandbox-volumes` assert those lines.
- `oshbx-prune-images` adds the pruning of images to the same file.
  This change starts once it is archived, and the pruning moves with the rest.

## Goals / Non-Goals

**Goals:**

- One implementation, in the core, of what Docker and Podman do the same way, in the words OpenShell uses.
- A plugin holds what is its compute driver's alone.
- With `plugins/docker` on, every call, message and exit is what it is today.

**Non-Goals:**

- A plugin for the VM driver of OpenShell, or for anything that does not speak the command line of Docker.
  Such a plugin calls `oshbx_driver` without a name and defines its hooks, as today.
- Choosing between `plugins/docker` and `plugins/podman` from `config`.
- Splitting what faces OpenShell out of the shared file: the driver configuration,
  the marker fragment and the names `<sandbox>-<suffix>`.
  No second implementation needs them apart yet.

## Decisions

### 1. The implementation moves to a core file named for the compute driver

`lib/oshbx/compute_driver.sh` is sourced by `oshbx` with the other core files.
It holds `compute_driver_<hook>` for the 13 hooks, the helpers they share
(`compute_driver_stage_build`, `compute_driver_image_user`, `compute_driver_volume_create`, `compute_driver_volumes_rm`,
`compute_driver_mounts_json`, `compute_driver_images_prune`) and `compute_driver_diagnose QUESTION`.
Every call is `"$COMPUTE_DRIVER" ...`, so the file names no tool and the test "The core names no tool" keeps passing.

Alternatives:

- Leave the file in `plugins/docker` and let `plugins/podman` source it.
  Each bundled plugin is turned on alone, by a copy or a link of its directory,
  so Podman would need Docker to be there too, and the logic that the specs of oshbx describe would stay in a plugin.
- A fallback in `driver_has` and `driver_call` to `compute_driver_<hook>` when the plugin lacks the hook.
  It changes the two functions every caller goes through.

### 2. `oshbx_driver [COMPUTE_DRIVER]` binds the hooks when it is called

Called with a name, `oshbx_driver`:

- stops, naming the value, when the name is not a lowercase letter, then lowercase letters, digits and `-`;
- sets `COMPUTE_DRIVER`;
- defines `<plugin>_driver_<hook>` for every one of the 13 hooks the plugin has not defined,
  each calling `compute_driver_<hook>`.

`driver_has` and `driver_call` stay as they are.
A hook that `plugin.sh` defines after the declaration replaces the one bound.
`diagnose` is not a driver hook: the plugin defines it and calls `compute_driver_diagnose QUESTION`,
so `plugins/docker` keeps `FAIL  docker: is Docker running?`.

The name is checked for its form, not against a list of compute drivers: a list would name `docker` in a core file.
A typo stops at the `command -v` of the preflight with `<typo> not found`, as a missing Docker does today.

Alternatives:

- A second declaration, `oshbx_compute_driver docker`.
  Two names for one idea, in a plugin of four lines.
- An array of build arguments and flags per plugin, from which the core assembles every call.
  It would describe the command line of Docker in a plugin, piece by piece.

### 3. One name serves three uses

`COMPUTE_DRIVER` is the executable, the key of the driver configuration and the name in what oshbx says:
`"${COMPUTE_DRIVER^} said so above` and `'podman volume rm'`.
For Docker and Podman all three are the value the gateway is set to.
A compute driver that differs gets a second variable then.

### 4. A plugin keeps what is its compute driver's alone

- `plugins/docker`: `oshbx_driver docker`, `DRIVER_BUILD_ARGS` with the check of BuildKit that is skipped,
  `docker_diagnose`.
- `plugins/podman`: `oshbx_driver podman`, `podman_diagnose`.
  Both have a README: Podman, `allow_driver_config = true` for the Podman driver, and `/bin/chown` in the image.
- The three messages that hardcoded `plugins/docker` name the directory of the plugin.

### 5. The mock records the name it is called by

`tests/bin/docker` writes `${0##*/}` where it writes `docker` today.
A case links it as `podman`, and the same mock answers a plugin that names `podman`:
the log shows `podman image inspect ...`.
The 43 cases that assert lines starting with `docker` see no difference.

## Risks / Trade-offs

- [Nothing has run on a real Podman.
  Five behaviors are read, not seen] → Task 3.2 checks each with a real Podman and OpenShell:
  - `build --progress=plain` is accepted.
    If not, `--progress=plain` moves to `DRIVER_BUILD_ARGS` of `plugins/docker`.
  - `image ls --filter dangling=true --filter label=...` works.
  - `image rm` without `-f` refuses an image that a stopped container uses.
  - The `chown` run gives a new volume to the image user under rootless Podman.
    If not, `plugins/podman` defines `driver_volumes_prepare` its own way.
  - The Podman driver takes `{"podman":{"mounts":[...]}}` and the labels of the volumes OpenShell attaches.
    If the key differs, `COMPUTE_DRIVER` becomes two variables.
- [`plugins/docker` and `plugins/podman` are both on] → `oshbx_driver` stops and names the two,
  as for any two driver plugins.
- [The gateway runs another compute driver than the plugin that is on] → oshbx does not read `gateway.toml`.
  The README of each plugin names the setting, and OpenShell refuses the sandbox.
- [The move changes a call or a message for Docker] → The 43 cases stay as written.
  `tests/image.sh` and a session run with a real Docker (task 3.3).

## Migration Plan

None.
With `plugins/docker` on, no call, message, image or layout marker changes,
so no image is built again and no sandbox is replaced.
`plugins/podman` does nothing until it is turned on.
Rolling back is a revert.
