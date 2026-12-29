# Tasks

Each specification has a test file under `tests/`, named after it, and each of its scenarios is a test case.
A task that says “verify the scenarios of X” puts those cases in the file of X.
The tasks of a change put the tests and the documentation in place that its own work calls for.

Start once `oshbx-prune-images` is in the archive: this change moves what it adds to `plugins/docker/plugin.sh`.

## 1. The core and the declaration

- [x] 1.1 Let `oshbx_driver` take the name of a compute driver (design 2).
      Stop with an error in `lib/oshbx/plugin.sh` when the name isn't a lowercase letter followed by lowercase letters,
      digits and `-`.
      Set `COMPUTE_DRIVER`.
      Define `<plugin>_driver_<hook>` for every driver hook the plugin hasn't defined,
      each calling `compute_driver_<hook>`.
      Add to `tests/plugin-api.bats` the case “A name of a compute driver
      that is not one” of `plugin-api` “Declarations.”
      Also add “A driver without a name” of `plugin-api` “A named compute driver.”
      Verify the two cases pass.
      The first must fail when `oshbx_driver` lacks the check of the name.
      Every other file under `tests/` must pass as before.
- [x] 1.2 Move what Docker and Podman do the same way to `lib/oshbx/compute_driver.sh` (designs 1, 3 and 4).
      That is every function of `plugins/docker/plugin.sh` but the build arguments of BuildKit and `docker_diagnose`,
      renamed `compute_driver_*`.
      Route every call and every message through `COMPUTE_DRIVER` or the directory of the plugin.
      Source the file in `oshbx` after `lib/oshbx/plugin.sh`.
      Reduce `plugins/docker/plugin.sh` to `oshbx_driver docker`, `DRIVER_BUILD_ARGS` and `docker_diagnose`.
      Verify the 43 cases of `sandbox-image` and `sandbox-volumes` pass without one of them changing.
      Every other file under `tests/` must pass too, the case “The core refers to no tool” of `plugin-api` included.
- [x] 1.3 Make the mock record the name it's called by (design 5).
      Add to `tests/plugin-api.bats` the cases “A plugin without hooks,” “The key of the driver configuration”
      and “A hook of the plugin replaces one.”
      All are of `plugin-api` “A named compute driver.”
      Use `plugins/docker` off, a plugin that names `podman` and the mock linked as `podman`.
      Verify the three cases pass, that “A plugin without hooks” fails when the binding of `oshbx_driver` goes.
      Also verify that “A hook of the plugin replaces one” fails when the binding replaces a hook the plugin defines.
- [x] 1.4 Document the declaration in `docs/reference.md` alone.
      The `oshbx_driver` row says `oshbx_driver [COMPUTE_DRIVER]`.
      It also says that a named compute driver gets the driver hooks of oshbx, which a hook of the plugin may replace.
      The paragraph on the driver hooks points to `lib/oshbx/compute_driver.sh`.
      Verify `hk check --all` passes on the file.

## 2. `plugins/podman`

- [x] 2.1 Add `plugins/podman/plugin.sh`
      (design 4): `oshbx_driver podman`, and `podman_diagnose`, which checks whether Podman can run a container.
      The `README.md` beside it lists Podman,
      `allow_driver_config = true` for the Podman driver and `/bin/chown` in the image as its needs.
      Add to `tests/bundled-plugins.bats` the cases “Podman instead of Docker” and “Docker
      and Podman on” of `bundled-plugins` “The Podman driver plugin.”
      The case “Podman isn't running” of `diagnose` “Checks of every link” goes into `tests/diagnose.bats`.
      Put “No compute driver” of `sessions` “Bringing the sandbox up to date” into `tests/sessions.bats`.
      In the `README.md` of the repository, add `podman` to the row of the plugins.
      Name Podman among the needs of the host, for `plugins/podman`.
      Verify the four cases pass, and that “Podman instead of Docker” fails when the plugin names `docker`.
      Check that “Docker and Podman on” fails when the setup accepts a second `oshbx_driver`.
      Also verify that `hk check --all` passes on the two README files.

## 3. The gateway's driver

- [x] 3.1 Check that the gateway runs the compute driver that the plugin that is on is for (designs 6 and 7).
      Add `gateway_driver` to `lib/oshbx/diagnose.sh`, which queries the gateway with `openshell gateway info -o json`.
      In `oshbx diagnose`, print one line.
      In the preflight of a session, stop before oshbx touches the sandbox.
      On another driver, give the two and their fix.
      Without an answer from the gateway, print that oshbx skipped the check and let a session go on.
      Make the mock of `openshell` answer `gateway info`, and let the cases that turn `plugins/podman` on,
      or a plugin that names `podman`, set `MOCK_GATEWAY_DRIVER=podman`.
      Add the cases “Another compute driver on the gateway” and “The gateway doesn't say” to `tests/diagnose.bats`
      and to `tests/sessions.bats`.
      In `README.md`, in `plugins/docker/README.md`
      and in the line of `docs/reference.md` on what `oshbx diagnose` checks, give the compute driver of the gateway.
      Verify the four cases pass, that each “Another compute driver on the gateway” fails
      when `gateway_driver` lacks its check.
      Also verify that every other file under `tests/` passes as before.
