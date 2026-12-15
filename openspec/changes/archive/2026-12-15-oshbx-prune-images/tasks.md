# Tasks

Each specification has a test file under `tests/`, named after it, and each of its scenarios is a test case.
A task that says “verify the scenarios of X” puts those cases in the file of X.
The task group of a change covers the tests and the documentation its own work calls for.

## 1. The removal and `oshbx prune`

- [x] 1.1 Extend the Docker mock in `tests/bin/docker` with images without a tag and `image ls`
      (design 5):
      `build` moves the file of a labeled tag it overwrites to `images/dangling/<id>`;
      `image rm` of an id fails while `MOCK_IMAGE_RM_FAIL` has a value, and otherwise removes the file,
      with the directory `dangling` when it's empty;
      `image ls` answers `image ls oshbx-base --format {{.Tag}}` with the tags
      and `image ls --filter dangling=true --filter label=oshbx.inputs --format {{.ID}}` with the ids,
      and calls anything else unsupported.
      Verify every file under `tests/` passes as before, with `bats --print-output-on-failure` on each.
- [x] 1.2 Write `docker_images_prune` in `plugins/docker/plugin.sh`
      (designs 2 and 3), and its call from `docker_driver_image_cleanup` when `CHAIN_HASHES` has a value (design 1).
      Widen the case “After the build” of `sandbox-image` “Removal of temporary tags” in `tests/sandbox-image.bats` to
      the temporary tags alone, since a second `docker image rm` appears.
      Add to that file the cases “After a build”
      and “The base changed” of `sandbox-image` “Removal of superseded images.”
      Verify the three cases pass, and that “After a build” fails
      when `docker_images_prune` lacks the listing of the images without a tag.
- [x] 1.3 Make `oshbx prune` remove images
      (design 4):
      in `prune()` of `lib/oshbx/sync.sh`, after the sandboxes and the volumes and before the message of the end,
      when the driver has `driver_image_prune` and `config` sets neither `from=` nor `template=`, run `chain_stages`,
      `chain_inputs` and `driver_call driver_image_prune`;
      write `docker_driver_image_prune` in `plugins/docker/plugin.sh`,
      which prints `pruned image: <tag or id>` per image and appends it to `$WORK/pruned`.
      Add to `tests/sandbox-image.bats` the case “oshbx prune” of `sandbox-image` “Removal of superseded images”.
      Add the cases “A sandbox still runs from it” of “An image a sandbox still runs from stays”
      and “A prebuilt source” of “Prebuilt sources keep their images” too,
      with `MOCK_IMAGE_RM_FAIL` set for the first command of each.
      Verify the three cases pass; that “A prebuilt source” fails
      when `docker_driver_image_prune` lacks the condition on `from=` and `template=`;
      and that the scenario of `command-interface` “Usage” named “The option of prune” still passes,
      since `oshbx prune` says `nothing to prune` when there is no such image.
- [x] 1.4 Document the removal in `docs/reference.md` alone, in one sentence each:
      the paragraph on `oshbx prune` says that it also removes the images oshbx no longer uses,
      the section “The image” says that oshbx removes old images when a command ends and
      that an image a sandbox still runs from stays until that sandbox no longer exists,
      and the list of driver hooks names `driver_image_prune`.
      Verify `hk check --all` passes on the file.

## 2. Real Docker

- [x] 2.1 Make `tests/image.sh` check the refusal the removal relies on (design 6).
      At the end of the loop over the stages of a base,
      the script creates a stopped container from the image built there and checks
      that `docker image rm` of its tag fails.
      It removes the container afterwards.
      Verify `tests/image.sh` passes with a real Docker, and fails when that `docker image rm` has `-f`.
