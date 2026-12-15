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
- A gateway runs one compute driver.
  With `compute_driver` unset it picks Kubernetes, then Podman, then Docker,
  and it forwards to the driver only the block of `--driver-config-json` that carries its name.
  `openshell gateway info -o json` names the driver as the one entry of `compute_drivers`,
  when the gateway is new enough and the caller is its admin.

## Goals / Non-Goals

**Goals:**

- One implementation, in the core, of what Docker and Podman do the same way, in the words OpenShell uses.
- A plugin holds what is its compute driver's alone.
- With `plugins/docker` on, every call, message and exit is what it is today.

**Non-Goals:**

- A plugin for another compute driver of OpenShell: the VM driver, which is legacy, and Kubernetes, not now.
  Or for anything that does not speak the command line of Docker:
  such a plugin calls `oshbx_driver` without a name and defines its hooks, as today.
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

### 6. The gateway says which compute driver it runs

`gateway_driver` asks the gateway, with `osx gateway info -o json`.
It prints the one name in `compute_drivers`, or nothing when the command fails or there is not exactly one.

- The name comes from the gateway, not from `gateway.toml`.
  The gateway may be remote, and with the driver picked for the user the file does not say it.
- `oshbx diagnose` prints one line: `ok` with the name; `FAIL` with the two and their fix on another driver;
  `ok` with `not checked` when the gateway does not say, which is no failure.
- A session makes the same check in its preflight, after the rules on the driver plugin.
  It stops on another driver, before the sandbox is touched, and goes on when the gateway does not say.
- The check is in the core.
  A plugin may replace `driver_preflight`, and this check must stay.
- It runs whenever a plugin that names a compute driver is on, whatever `from=` and `template=` say:
  the volumes of that plugin come from the store of its driver.

Alternatives:

- Read `compute_driver` from `gateway.toml`.
  The gateway may be remote, and a driver the gateway picked itself is not in the file.
- Stop when the gateway does not say.
  Every session would stop on an old gateway.

### 7. The mock answers `gateway info`

`tests/bin/openshell` answers with `compute_drivers: [{name: MOCK_GATEWAY_DRIVER}]`,
`docker` when the variable is unset, and fails on `MOCK_GATEWAY_INFO_FAIL`.
No case of today changes; the cases that turn `plugins/podman` on, or a plugin that names `podman`,
set `MOCK_GATEWAY_DRIVER=podman`.

## Risks / Trade-offs

- [Nothing has run on a real Podman, nor against a real gateway.
  Six behaviors are read, not seen] → Task 4.2 checks each with a real Podman and OpenShell:
  - `build --progress=plain` is accepted.
    If not, `--progress=plain` moves to `DRIVER_BUILD_ARGS` of `plugins/docker`.
  - `image ls --filter dangling=true --filter label=...` works.
  - `image rm` without `-f` refuses an image that a stopped container uses.
  - The `chown` run gives a new volume to the image user under rootless Podman.
    If not, `plugins/podman` defines `driver_volumes_prepare` its own way.
  - The Podman driver takes `{"podman":{"mounts":[...]}}` and the labels of the volumes OpenShell attaches.
    If the key differs, `COMPUTE_DRIVER` becomes two variables.
  - `openshell gateway info -o json` names the driver `podman` as the one entry of `compute_drivers`,
    so the check of decision 6 passes.
    If the form differs, `gateway_driver` follows it.
- [`plugins/docker` and `plugins/podman` are both on] → `oshbx_driver` stops and names the two,
  as for any two driver plugins.
- [The gateway runs another compute driver than the plugin that is on] → oshbx asks the gateway and stops (decision 6).
  The case "Another compute driver on the gateway" pins it.
- [The gateway does not say which compute driver it runs] → no failure, so that an old gateway stops no session.
  The case "The gateway does not say" pins it.
- [The move changes a call or a message for Docker] → The 43 cases stay as written.
  `tests/image.sh` and a session run with a real Docker (task 4.3).

## Migration Plan

None.
With `plugins/docker` on, no call, message, image or layout marker changes,
so no image is built again and no sandbox is replaced.
`plugins/podman` does nothing until it is turned on.
Rolling back is a revert.
