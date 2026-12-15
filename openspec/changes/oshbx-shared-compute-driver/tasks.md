# Tasks

Each specification has a test file under `tests/`, named after it, and each of its scenarios is a test case.
A task that says "verify the scenarios of X" lands those cases in the file of X.
A task group lands the tests and the documentation its own work calls for.

Start once `oshbx-prune-images` is archived: this change moves what it adds to `plugins/docker/plugin.sh`.

## 1. The core and the declaration

- [x] 1.1 Let `oshbx_driver` take the name of a compute driver
      (design 2):
      in `lib/oshbx/plugin.sh`, stop and name the value when the name is not a lowercase letter, then lowercase letters,
      digits and `-`; set `COMPUTE_DRIVER`;
      define `<plugin>_driver_<hook>` for every driver hook the plugin has not defined,
      each calling `compute_driver_<hook>`.
      Add to `tests/plugin-api.bats` the cases "A name of a compute driver
      that is not one" of `plugin-api` "Declarations"
      and "A driver without a name" of `plugin-api` "A named compute driver".
      Verify the two cases pass, that the first fails when the check of the name is removed,
      and that every other file under `tests/` passes as before.
- [x] 1.2 Move what Docker and Podman do the same way to `lib/oshbx/compute_driver.sh`
      (designs 1, 3 and 4):
      every function of `plugins/docker/plugin.sh` but the build arguments of BuildKit and `docker_diagnose`,
      renamed `compute_driver_*`, with every call and every message through `COMPUTE_DRIVER`
      or the directory of the plugin; source the file in `oshbx` after `lib/oshbx/plugin.sh`;
      reduce `plugins/docker/plugin.sh` to `oshbx_driver docker`, `DRIVER_BUILD_ARGS` and `docker_diagnose`.
      Verify the 43 cases of `sandbox-image` and `sandbox-volumes` pass without one of them changing,
      and so does every other file under `tests/`, the case "The core names no tool" of `plugin-api` included.
- [x] 1.3 Make the mock record the name it is called by
      (design 5),
      and add to `tests/plugin-api.bats` the cases "A plugin without hooks",
      "The key of the driver configuration"
      and "A hook of the plugin replaces one" of `plugin-api` "A named compute driver", with `plugins/docker` off,
      a plugin that names `podman` and the mock linked as `podman`.
      Verify the three cases pass, that "A plugin without hooks" fails when the binding of `oshbx_driver` is removed,
      and that "A hook of the plugin replaces one" fails when the binding replaces a hook the plugin defines.
- [x] 1.4 Document the declaration in `docs/reference.md` alone:
      the `oshbx_driver` row says `oshbx_driver [COMPUTE_DRIVER]` and
      that a named compute driver gets the driver hooks of oshbx, which a hook of the plugin may replace;
      the paragraph on the driver hooks points to `lib/oshbx/compute_driver.sh`.
      Verify `hk check --all` passes on the file.

## 2. `plugins/podman`

- [x] 2.1 Add `plugins/podman/plugin.sh`
      (design 4):
      `oshbx_driver podman`, and `podman_diagnose`, which asks whether Podman can run a container; and its `README.md`,
      which names Podman, `allow_driver_config = true` for the Podman driver and `/bin/chown` in the image as its needs.
      Add to `tests/bundled-plugins.bats` the cases "Podman instead of Docker"
      and "Two driver plugins on" of `bundled-plugins` "The Podman driver plugin",
      to `tests/diagnose.bats` the case "Podman is not running" of `diagnose` "Every link is checked",
      and to `tests/sessions.bats` the case "No compute driver" of `sessions` "The sandbox is brought up to date".
      In the `README.md` of the repository,
      add `podman` to the row of the plugins and name Podman among the needs of the host, for `plugins/podman`.
      Verify the four cases pass, that "Podman instead of Docker" fails when the plugin names `docker`,
      that "Two driver plugins on" fails when a second `oshbx_driver` is accepted,
      and that `hk check --all` passes on the two README files.

## 3. The gateway's driver

- [ ] 3.1 Check that the gateway runs the compute driver that the plugin that is on is for
      (designs 6 and 7):
      add `gateway_driver` to `lib/oshbx/diagnose.sh`, which asks the gateway with `openshell gateway info -o json`;
      in `oshbx diagnose`, print one line, and in the preflight of a session, stop before the sandbox is touched;
      on another driver, name the two and their fix; when the gateway does not say,
      print that the check was skipped and let a session go on.
      Make the mock of `openshell` answer `gateway info`, and let the cases that turn `plugins/podman` on,
      or a plugin that names `podman`, set `MOCK_GATEWAY_DRIVER=podman`.
      Add the cases "Another compute driver on the gateway" and "The gateway does not say" to `tests/diagnose.bats`
      and to `tests/sessions.bats`.
      In `README.md`, in `plugins/docker/README.md`
      and in the line of `docs/reference.md` on what `oshbx diagnose` checks, name the compute driver of the gateway.
      Verify the four cases pass, that each "Another compute driver on the gateway" fails when its check is removed,
      and that every other file under `tests/` passes as before.

## 4. Checks before the change is archived

- [ ] 4.1 Run `hk check --all` and every test file, with `bats --print-output-on-failure` on each file under `tests/`.
      Verify both pass.
- [ ] 4.2 With a real Podman and a real OpenShell whose gateway runs its Podman driver, turn `plugins/podman` on,
      start a session on a repository, and check the six behaviors that design.md lists as read, not seen.
      Verify each holds.
      Apply the fallback of design.md to any that does not, and tell the user,
      since the case "Podman instead of Docker" may change with it.
- [ ] 4.3 With a real Docker and `plugins/docker` on, run `tests/image.sh`,
      then start a session on a repository whose sandbox exists.
      Verify `tests/image.sh` passes, and that the session builds no image and replaces no sandbox.
