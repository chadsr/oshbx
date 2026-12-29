# Design

## Context

See proposal.md for why.
The facts behind the approach:

- The core calls a driver through 13 `driver_*` hooks and `driver_has`/`driver_call` alone,
  the exit trap of `oshbx` included.
  A test fails when a core file names `docker`.
- `plugins/docker/plugin.sh` is 21 functions in 264 lines.
  Four of them never call Docker.
  Those four are the mounts JSON, the marker fragment, the create args, and the hook of prune that logs.
  The others mix an algorithm with a call of the `docker` command.
- Plugins share one shell with the core.
  A declaration can define functions, and what `plugin.sh` defines later replaces what it defined earlier.
- OpenShell keys `--driver-config-json` by its compute driver: `{"docker":...}` in oshbx,
  `{"kubernetes":...}` in its guide.
  It lets a driver take that flag with `allow_driver_config = true` alone.
- Podman speaks the command line of Docker for everything the plugin calls, as far as reading goes: `build`,
  `image inspect`, `image ls`, `image rm`, `run`, `volume create`, `volume inspect`, `volume rm`,
  `volume ls` and `info`.
- The Docker mock records every call as `docker <arguments>`,
  and the cases of `sandbox-image` and `sandbox-volumes` assert those lines.
- `oshbx-prune-images` adds the pruning of images to the same file.
  This change starts once it's in the archive, and the pruning moves with the rest.
- A gateway runs one compute driver.
  With `compute_driver` unset it picks Kubernetes, then Podman, then Docker.
  It forwards to the driver the block of `--driver-config-json` that has its name, without the other blocks.
  `openshell gateway info -o json` gives the driver as the one entry of `compute_drivers`.
  This works when the gateway is new enough and the caller is its administrator.

## Goals / non-goals

**Goals:**

- One set of functions, in the core, for what Docker and Podman do the same way, in the words OpenShell uses.
- A plugin holds what's its compute driver's alone.
- With `plugins/docker` on, every call, message and exit is what it is today.

**Non-goals:**

- A plugin for another compute driver of OpenShell, the legacy VM driver, or Kubernetes.
  A later change may take them up.
  Or for anything that doesn't speak the command line of Docker:
  such a plugin calls `oshbx_driver` without a name and defines its hooks, as today.
- Choosing between `plugins/docker` and `plugins/podman` from `config`.
- Splitting what faces OpenShell out of the shared file: the driver configuration,
  the marker fragment and the names `<sandbox>-<suffix>`.
  A second set of functions can use them together for now.

## Decisions

### 1. The shared functions move to a core file named for the compute driver

`oshbx` sources `lib/oshbx/compute_driver.sh` with the other core files.
It holds `compute_driver_<hook>` for the 13 hooks, the helpers they share
(`compute_driver_stage_build`, `compute_driver_image_user`, `compute_driver_volume_create`, `compute_driver_volumes_rm`,
`compute_driver_mounts_json`, `compute_driver_images_prune`) and `compute_driver_diagnose QUESTION`.
Every call is `"$COMPUTE_DRIVER" ...`.
The file refers to no tool, and the test “The core refers to no tool” keeps passing.

The other ways are listed below.

- Leave the file in `plugins/docker` and let `plugins/podman` source it.
  The setup turns each bundled plugin on alone, by a copy or a link of its directory.
  Podman would need Docker to be there too.
  The logic that the specs of oshbx describe would remain in a plugin.
- A fallback in `driver_has` and `driver_call` to `compute_driver_<hook>` when the plugin lacks the hook.
  It changes the two functions every caller goes through.

### 2. `oshbx_driver [COMPUTE_DRIVER]` binds the hooks when it's called

Called with a name, `oshbx_driver`:

- stops, naming the value, when the name isn't a lowercase letter, then lowercase letters, digits and `-`;
- sets `COMPUTE_DRIVER`;
- defines `<plugin>_driver_<hook>` for every one of the 13 hooks the plugin hasn't defined,
  each calling `compute_driver_<hook>`.

`driver_has` and `driver_call` stay as they are.
A hook that `plugin.sh` defines after the declaration replaces the one bound.
`diagnose` isn't a driver hook: the plugin defines it and calls `compute_driver_diagnose QUESTION`,
so `plugins/docker` keeps `FAIL  docker: is Docker running?`.

oshbx checks the form of the name alone, because a list would name `docker` in a core file.
A typo stops at the `command -v` of the preflight with `<typo> not found`, as a missing Docker does today.

The other ways are listed below.

- A second declaration, `oshbx_compute_driver docker`.
  One idea would have two names, in a plugin of four lines.
- An array of build arguments and flags per plugin, from which the core assembles every call.
  It would describe the command line of Docker in a plugin, piece by piece.

### 3. One name serves three uses

`COMPUTE_DRIVER` is the executable, the key of the driver configuration and the name in what oshbx says:
`"${COMPUTE_DRIVER^} said so above` and `'podman volume rm'`.
For Docker and Podman all three are the value of `compute_driver` in the gateway.
A compute driver that differs gets a second variable then.

### 4. A plugin keeps what's its compute driver's alone

- `plugins/docker`: `oshbx_driver docker`, `DRIVER_BUILD_ARGS` with the check of BuildKit that oshbx skips,
  `docker_diagnose`.
- `plugins/podman`: `oshbx_driver podman`, `podman_diagnose`.
  Both have a README, with Podman, `allow_driver_config = true` for the Podman driver, and `/bin/chown` in the image.
- The messages that hardcoded `plugins/docker` give the directory of the plugin.

### 5. The mock records the name it's called by

`tests/bin/docker` writes `${0##*/}` where it writes `docker` today.
A case links it as `podman`, and the same mock works for a plugin that declares `podman`:
the log shows `podman image inspect ...`.
The 43 cases that assert lines starting with `docker` still pass.

### 6. The gateway says which compute driver it runs

`gateway_driver` queries the gateway, with `openshell gateway info -o json`.
It prints the one name in `compute_drivers`, or nothing when the command fails or the count differs from one.

- The name comes from the gateway, not from `gateway.toml`.
  The gateway may be remote, and with the driver picked for the user the file doesn't say it.
- `oshbx diagnose` prints one line.
  The line is `ok` with the name, or `FAIL` with the two and their fix on another driver.
  A gateway that doesn't say gets `ok` with `not checked`, which is no failure.
- A session makes the same check in its preflight, after the rules on the driver plugin.
  It stops on another driver before oshbx touches the sandbox, and goes on without an answer from the gateway.
- The check is in the core.
  A plugin may replace `driver_preflight`, and this check must stay.
- It runs whenever a plugin that declares a compute driver is on, whatever `from=` and `template=` say.
  The volumes of that plugin come from the store of its driver.

The other ways are listed below.

- Read `compute_driver` from `gateway.toml`.
  The gateway may be remote, and a driver the gateway picked itself isn't in the file.
- Stop when the gateway doesn't say.
  Every session would stop on an old gateway.

### 7. The mock answers `gateway info`

`tests/bin/openshell` answers with `compute_drivers: [{name: MOCK_GATEWAY_DRIVER}]`,
`docker` when the variable is unset, and fails on `MOCK_GATEWAY_INFO_FAIL`.
The cases of today stay as they are.
The cases that turn `plugins/podman` on, or a plugin that declares `podman`, set `MOCK_GATEWAY_DRIVER=podman`.

## Risks / trade-offs

- [Nothing has run on a real Podman, nor against a real gateway.
  These behaviors come from reading and not from a run] → Check each with a real Podman and OpenShell:
  - Docker accepts `build --progress=plain`.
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
- [`plugins/docker` and `plugins/podman` are both on] → `oshbx_driver` stops and gives the two,
  as for any two driver plugins.
- [The gateway runs another compute driver than the plugin that is on] → oshbx queries the gateway and stops
  (decision 6).
  The case “Another compute driver on the gateway” pins it.
- [The gateway doesn't say which compute driver it runs] → no failure, so that an old gateway stops no session.
  The case “The gateway doesn't say” pins it.
- [The move changes a call or a message for Docker] → The 43 cases stay as written.
  `tests/image.sh` and a session run with a real Docker.

## Migration plan

None.
With `plugins/docker` on, no call, message, image or layout marker changes,
so nothing needs a new image and each sandbox keeps its image.
`plugins/podman` does nothing until it's turned on.
Rolling back is a revert.
