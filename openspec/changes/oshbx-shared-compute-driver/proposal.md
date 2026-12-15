# Proposal

## Why

OpenShell's gateway picks a compute driver with `compute_driver = "docker"`, and Docker and Podman are two of them,
but everything oshbx does for Docker, building the image chain, the volumes and the pruning of images,
is in `plugins/docker/plugin.sh`, welded to the `docker` command.
A Podman driver would be a copy of its 264 lines, and every fix would have to be made twice,
while logic that the specs of oshbx describe stays out of the core.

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

Nothing is **BREAKING**: `oshbx_driver` without a name means what it does today, and with `plugins/docker` on,
no command, option, message or call changes.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `plugin-api`: `oshbx_driver` takes the optional name of a compute driver.
  A plugin that names one gets the driver hooks oshbx provides for it, and may replace any of them.
- `bundled-plugins`: the Podman driver plugin ships beside the Docker one.
- `diagnose`: the `diagnose` hook of the Podman plugin checks Podman and the sandbox image.
- `sessions`: a session checks that the command of the compute driver that is on is there, not Docker alone.

## Impact

- **Code:** `lib/oshbx/compute_driver.sh` is new and holds about 240 lines moved from `plugins/docker/plugin.sh`;
  `oshbx_driver` in `lib/oshbx/plugin.sh` takes the name; `oshbx` sources the new file;
  `plugins/docker/plugin.sh` keeps about 8 lines; `plugins/podman/plugin.sh` and its `README.md` are new.
- **Tests:** the 43 cases of `sandbox-image` and `sandbox-volumes` that record the calls of the Docker mock stay
  as they are and keep passing unchanged.
  New cases land in `plugin-api`, `bundled-plugins`, `diagnose` and `sessions`.
- **Documentation:** the `oshbx_driver` row and the paragraph on driver hooks in `docs/reference.md`;
  the row of the plugins and the needs of the host in `README.md`.
- **Order:** after `oshbx-prune-images`, which adds to the same file.
- **Out of scope:** the VM driver of OpenShell, whose mounts are host bind mounts and which writes its own hooks.
- **Risk:** nothing has run on a real Podman. design.md lists the five behaviors to check there
  and what to fall back to.
