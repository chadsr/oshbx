# Proposal

## Why

OpenShell's gateway picks a compute driver with `compute_driver = "docker"`, and Docker and Podman are two of them,
but everything oshbx does for Docker, building the image chain, the volumes and the pruning of images,
is in `plugins/docker/plugin.sh`, welded to the `docker` command.
A Podman driver would be a copy of its 264 lines, and every fix would have to be made twice,
while logic that the specs of oshbx describe stays out of the core.
Nothing checks that the gateway runs the compute driver that the plugin that is on is for.
With `compute_driver` unset the gateway picks Kubernetes, then Podman, then Docker,
so `plugins/docker` builds its images in a store that the driver of the gateway may not read.

## What Changes

- What Docker and Podman do the same way moves to the core, in `lib/oshbx/compute_driver.sh`,
  where every call goes through `COMPUTE_DRIVER`.
  The core still names no tool.
- `oshbx_driver` takes the optional name of a compute driver, the value the gateway is set to: `oshbx_driver docker`.
  A plugin that names one gets that implementation of every driver hook it does not define itself.
- `plugins/docker` keeps what is Docker's alone:
  the build arguments of BuildKit and the question of its `diagnose` hook.
- `plugins/podman` ships, off by default like `plugins/docker`, with what is Podman's alone.
- The three messages that hardcoded `plugins/docker` name the plugin that is on.
- `oshbx diagnose` and every session ask the gateway which compute driver it runs.
  On another driver than the one the plugin that is on is for, oshbx stops and names the two and their fix.
  When the gateway does not say, `oshbx diagnose` prints that the check was skipped and a session goes on.

One configuration is **BREAKING**: a gateway on another compute driver than the plugin
that is on. oshbx ran on such a machine and stops now, before the sandbox is touched.
Otherwise nothing is **BREAKING**: `oshbx_driver` without a name means what it does today, and with `plugins/docker` on,
no command, option, message or call changes.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `plugin-api`: `oshbx_driver` takes the optional name of a compute driver.
  A plugin that names one gets the driver hooks oshbx provides for it, and may replace any of them.
- `bundled-plugins`: the Podman driver plugin ships beside the Docker one.
- `diagnose`: the `diagnose` hook of the Podman plugin checks Podman and the sandbox image;
  one line says which compute driver the gateway runs, when a plugin that names one is on.
- `sessions`: a session checks that the gateway runs the compute driver of the plugin that is on and
  that its command is there, not Docker alone.

## Impact

- **Code:** `lib/oshbx/compute_driver.sh` is new and holds about 240 lines moved from `plugins/docker/plugin.sh`;
  `oshbx_driver` in `lib/oshbx/plugin.sh` takes the name; `oshbx` sources the new file;
  `plugins/docker/plugin.sh` keeps about 8 lines; `plugins/podman/plugin.sh` and its `README.md` are new.
  `gateway_driver` in `lib/oshbx/diagnose.sh` asks the gateway which compute driver it runs,
  for `oshbx diagnose` and for the preflight of a session.
- **Tests:** the 43 cases of `sandbox-image` and `sandbox-volumes` that record the calls of the Docker mock stay
  as they are and keep passing unchanged.
  New cases land in `plugin-api`, `bundled-plugins`, `diagnose` and `sessions`,
  among them "Another compute driver on the gateway" and "The gateway does not say" in `diagnose` and in `sessions`.
- **Documentation:** the `oshbx_driver` row,
  the paragraph on driver hooks and what `oshbx diagnose` checks in `docs/reference.md`;
  the row of the plugins and the needs of the host in `README.md`;
  the needs of the host in the `README.md` of `plugins/docker`.
- **Order:** after `oshbx-prune-images`, which adds to the same file.
- **Out of scope:** the other compute drivers of OpenShell: the VM driver, which is legacy, and Kubernetes,
  whose images come from a registry.
  Not now.
- **Risk:** nothing has run on a real Podman,
  nor against the answer of a real gateway to `gateway info`. design.md lists the six behaviors to check there
  and what to fall back to.
