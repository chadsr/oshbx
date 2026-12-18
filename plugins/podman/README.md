# podman

The optional Podman compute driver of oshbx.
It builds the image chain and manages Podman volumes.

- **Needs on the host** the Podman engine.
  The host also needs an OpenShell gateway whose `compute_driver` is `podman` with `allow_driver_config = true`,
  in `gateway.toml`.
- **Needs in the sandbox** `/bin/chown` in the sandbox image.
- **Declares** `oshbx_driver podman`, so image build, volume lifecycle,
  `--driver-config-json` mounts keyed `podman` and `diagnose` checks come from oshbx.

Turn it on with `oshbx plugins enable podman`.
The [podman](https://chadsr.github.io/oshbx/plugins/podman.html) page of the docs has more.
