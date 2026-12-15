# Tasks

Each specification has a test file under `tests/`, named after it, and each of its scenarios is a test case.
A task that says "verify the scenarios of X" lands those cases in the file of X.
A task group lands the tests and the documentation its own work calls for.

## 1. The removal and `oshbx prune`

- [x] 1.1 Teach the Docker mock in `tests/bin/docker` images without a tag and `image ls`
      (design 5):
      `build` moves the file of a labeled tag it overwrites to `images/dangling/<id>`;
      `image rm` of an id fails while `MOCK_IMAGE_RM_FAIL` is set, and otherwise removes the file,
      with the directory `dangling` when it is empty;
      `image ls` answers `image ls oshbx-base --format {{.Tag}}` with the tags
      and `image ls --filter dangling=true --filter label=oshbx.inputs --format {{.ID}}` with the ids,
      and calls anything else unsupported.
      Verify every file under `tests/` passes as before, with `bats --print-output-on-failure` on each.
- [x] 1.2 Write `docker_images_prune` in `plugins/docker/plugin.sh`
      (designs 2 and 3), and its call from `docker_driver_image_cleanup` when `CHAIN_HASHES` is set (design 1).
      Widen the case "After the build" of `sandbox-image` "Temporary tags are removed" in `tests/sandbox-image.bats` to
      the temporary tags alone, since a second `docker image rm` appears.
      Add to that file the cases "After a build"
      and "The base changed" of `sandbox-image` "Superseded images are removed".
      Verify the three cases pass, and that "After a build" fails
      when the listing of the images without a tag is left out of `docker_images_prune`.
- [x] 1.3 Make `oshbx prune` remove images
      (design 4):
      in `prune()` of `lib/oshbx/sync.sh`, after the sandboxes and the volumes and before the message of the end,
      when the driver has `driver_image_prune` and `config` sets neither `from=` nor `template=`, run `chain_stages`,
      `chain_inputs` and `driver_call driver_image_prune`;
      write `docker_driver_image_prune` in `plugins/docker/plugin.sh`,
      which prints `pruned image: <tag or id>` per image and appends it to `$WORK/pruned`.
      Add to `tests/sandbox-image.bats` the cases "oshbx prune"
      and "A prebuilt source" of `sandbox-image` "Superseded images are removed"
      and "No image is removed with a prebuilt source",
      and "A sandbox still runs from it" of "An image a sandbox still runs from stays",
      with `MOCK_IMAGE_RM_FAIL` set for its first command.
      Verify the three cases pass; that "A prebuilt source" fails when the condition on `from=`
      and `template=` is removed; and that the scenario of `command-interface` "Usage" named "The option of prune" still
      passes, since `oshbx prune` says `nothing to prune` when there is no such image.
- [x] 1.4 Document the removal in `docs/reference.md` alone, in one sentence each:
      the paragraph on `oshbx prune` says that it also removes the images oshbx no longer uses,
      the section "The image" says that old images are removed when a command ends and
      that one a sandbox still runs from stays until that sandbox is gone,
      and the list of driver hooks names `driver_image_prune`.
      Verify `hk check --all` passes on the file.

## 2. Real Docker

- [ ] 2.1 Make `tests/image.sh` check the refusal the removal relies on
      (design 6):
      at the end of the loop over the stages of a base, create a stopped container from the image built there,
      check that `docker image rm` of its tag fails, and remove the container.
      Verify `tests/image.sh` passes with a real Docker, and fails when `-f` is given to that `docker image rm`.

## 3. Checks before the change is archived

- [ ] 3.1 Run `hk check --all` and every test file, with `bats --print-output-on-failure` on each file under `tests/`.
      Verify both pass.
- [ ] 3.2 With a real Docker and a real OpenShell, check the risk of design.md:
      build the image with a session on one repository, change a file of a layer,
      and start a session on a second repository.
      The previous final image has no tag then and stays,
      because the sandbox of the first repository still runs from it.
      Start a session on the first repository, which replaces its sandbox:
      the previous image is gone when that command ends.
      Verify both hold, with `docker image ls`.
      If the previous image goes while the first sandbox exists,
      drop the listing of the images without a tag from `docker_images_prune`, keep the removal of the base tags,
      and tell the user, since the scenarios "After a build" and "A sandbox still runs from it" change with it.
