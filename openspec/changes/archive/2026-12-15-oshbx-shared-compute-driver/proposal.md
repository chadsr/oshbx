# Proposal

## Why

OpenShell's gateway picks a compute driver with `compute_driver = "docker"`, and Docker and Podman are two of them.
Everything oshbx does for Docker is in `plugins/docker/plugin.sh` though, welded to the `docker` command.
That covers building the image chain, the volumes and the pruning of images.
A Podman driver would be a copy of its 264 lines, and every fix would come twice.
Logic that the specs of oshbx describe stays out of the core meanwhile. oshbx doesn't check
that the gateway runs the compute driver that the plugin that is on is for.
With `compute_driver` unset the gateway picks Kubernetes, then Podman, then Docker.
`plugins/docker` then builds its images in a store that the driver of the gateway may not read.

## What changes

- What Docker and Podman do the same way moves to the core, in `lib/oshbx/compute_driver.sh`,
  where every call goes through `COMPUTE_DRIVER`.
  The core still refers to no tool.
- `oshbx_driver` takes the optional name of a compute driver, the value of `compute_driver` in the gateway:
  `oshbx_driver docker`.
  A plugin that declares one gets the shared code of every driver hook it doesn't define itself.
- `plugins/docker` keeps what's Docker's alone: the build arguments of BuildKit and the question of its `diagnose` hook.
- `plugins/podman` comes with oshbx, off by default like `plugins/docker`, with what's Podman's alone.
- The messages that hardcoded `plugins/docker` say which plugin is on.
- `oshbx diagnose` and each session send the gateway a query for the compute driver it runs.
  On another driver than the one the plugin that is on is for, oshbx stops and gives the two and their fix.
  Without an answer from the gateway, `oshbx diagnose` prints that it skipped the check and a session goes on.

One configuration is **BREAKING**: a gateway on another compute driver than the plugin
that is on. oshbx ran on such a machine and stops now, before it touches the sandbox.
Otherwise nothing is **BREAKING**: `oshbx_driver` without a name means what it does today, and with `plugins/docker` on,
no command, option, message, or call changes.

## Capabilities

### New capabilities

None.

### Modified capabilities

- `plugin-api`: `oshbx_driver` takes the optional name of a compute driver.
  A plugin that declares one gets the driver hooks oshbx provides for it, and may replace any of them.
- `bundled-plugins`: the Podman driver plugin comes beside the Docker one.
- `diagnose`: the `diagnose` hook of the Podman plugin checks Podman and the sandbox image.
  One line says which compute driver the gateway runs, when a plugin that declares one is on.
- `sessions`: a session checks that the gateway runs the compute driver of the plugin that is on and
  that its command is there, not Docker alone.

## Impact

- **Code:** `lib/oshbx/compute_driver.sh` is new and holds about 240 lines moved from `plugins/docker/plugin.sh`.
  `oshbx_driver` in `lib/oshbx/plugin.sh` takes the name, and `oshbx` sources the new file.
  `plugins/docker/plugin.sh` keeps about 8 lines.
  `plugins/podman/plugin.sh` and its `README.md` are new.
  `gateway_driver` in `lib/oshbx/diagnose.sh` queries the gateway about the compute driver it runs,
  for `oshbx diagnose` and for the preflight of a session.
- **Tests:** the 43 cases of `sandbox-image` and `sandbox-volumes` that record the calls of the Docker mock stay
  as they are and keep passing unchanged.
  New cases go into `plugin-api`, `bundled-plugins`, `diagnose` and `sessions`,
  among them “Another compute driver on the gateway” and “The gateway doesn't say” in `diagnose` and in `sessions`.
- **Documentation:** the `oshbx_driver` row,
  the paragraph on driver hooks and what `oshbx diagnose` checks in `docs/reference.md`.
  Also the row of the plugins and the needs of the host in `README.md`,
  and the needs of the host in the `README.md` of `plugins/docker`.
- **Order:** after `oshbx-prune-images`, which adds to the same file.
- **Out of scope:** the other compute drivers of OpenShell,
  namely the legacy VM driver and Kubernetes with its registry images.
  A later change may take them up.
- **Risk:** nothing has run on a real Podman,
  nor against the answer of a real gateway to `gateway info`. design.md lists the six behaviors to check there
  and what to fall back to.
