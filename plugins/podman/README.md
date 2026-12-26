# `podman` plugin

The optional Podman compute driver of oshbx.
It builds the image chain and manages the Podman volumes a plugin mounts.

- **Needs on the host** the Podman engine.
  The host also needs an OpenShell gateway whose `compute_driver` is `podman`, and, for a plugin that mounts a volume,
  `allow_driver_config = true` in `gateway.toml`.
- **Names** its compute driver with a `driver podman` line of its `plugin.conf`: image build,
  the volumes of `mount` lines, `--driver-config-json` mounts keyed `podman` and `diagnose` checks come from oshbx.

Turn it on with `oshbx plugins enable podman`.
The [podman](https://chadsr.github.io/oshbx/plugins/podman.html) page of the docs has more.
