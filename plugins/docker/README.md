# docker

The optional Docker compute driver of oshbx.
It builds the image chain and manages Docker volumes.

- **Needs on the host** the Docker engine.
  The host also needs an OpenShell gateway whose `compute_driver` is `docker` with `allow_driver_config = true`,
  in `gateway.toml`.
- **Needs in the sandbox** `/bin/chown` in the sandbox image.
- **Declares** `oshbx_driver`, with image build, volume lifecycle, `--driver-config-json` mounts, and `diagnose` checks.

Turn it on with `oshbx plugins enable docker`.
The [docker](https://chadsr.github.io/oshbx/plugins/docker.html) page of the docs has more.
