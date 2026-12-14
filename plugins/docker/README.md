# docker

Optional Docker compute driver for oshbx: builds the image chain and manages
Docker volumes.

- **Needs on the host:** Docker and `allow_driver_config = true` in OpenShell's
  `gateway.toml`.
- **Needs in the sandbox:** `/bin/chown` in the sandbox image.
- **Declares:** `oshbx_driver` with image build, volume lifecycle,
  `--driver-config-json` mounts, and `diagnose` checks.
