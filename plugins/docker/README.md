# `docker` plugin

The optional Docker compute driver of oshbx.
It builds the image chain and manages the Docker volumes a plugin mounts.

- **Needs on the host** the Docker engine.
  The host also needs an OpenShell gateway whose `compute_driver` is `docker`, and, for a plugin that mounts a volume,
  `allow_driver_config = true` in `gateway.toml`.
- **Declares** `oshbx_driver`, with image build, the volumes of `oshbx_mount`, their `--driver-config-json` mounts,
  and `diagnose` checks.

Turn it on with `oshbx plugins enable docker`.
The [docker](https://chadsr.github.io/oshbx/plugins/docker.html) page of the docs has more.
