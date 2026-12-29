# Tasks

Each specification has a test file under `tests/`, named after it, and each of its scenarios is a test case.
A task that says “verify the scenarios of X” puts those cases in the file of X.
The task group of a change covers the tests and the documentation its own work calls for.

## 1. The removal and `oshbx prune`

- [x] 1.1 Extend the Docker mock in `tests/bin/docker` with images without a tag and `image ls` (design 5).
      `build` moves the file of a labeled tag it overwrites to `images/dangling/<id>`.
      `image rm` of an id fails while `MOCK_IMAGE_RM_FAIL` has a value.
      Otherwise it removes the file, with the directory `dangling` when it's empty.
      `image ls` answers `image ls oshbx-base --format {{.Tag}}` with the tags.
      For `image ls --filter dangling=true --filter label=oshbx.inputs --format {{.ID}}`, it prints the ids.
      Any other form is unsupported.
      Verify every file under `tests/` passes as before, with `bats --print-output-on-failure` on each.
- [x] 1.2 Write `docker_images_prune` in `plugins/docker/plugin.sh`
      (designs 2 and 3), and its call from `docker_driver_image_cleanup` when `CHAIN_HASHES` has a value (design 1).
      Widen the case “After the build” of `sandbox-image` “Removal of temporary tags” in `tests/sandbox-image.bats` to
      the temporary tags alone, since a second `docker image rm` appears.
      Add to that file the cases “After a build”
      and “The base changed” of `sandbox-image` “Removal of superseded images.”
      Verify the three cases pass, and that “After a build” fails
      when `docker_images_prune` lacks the listing of the images without a tag.
- [x] 1.3 Make `oshbx prune` remove images (design 4).
      In `prune()` of `lib/oshbx/sync.sh`, after the sandboxes and the volumes and before the message of the end,
      run the removal.
      It runs when the driver has `driver_image_prune` and `config` sets neither `from=` nor `template=`.
      Run `chain_stages`, `chain_inputs` and `driver_call driver_image_prune` there.
      Write `docker_driver_image_prune` in `plugins/docker/plugin.sh`.
      It prints `pruned image: <tag or id>` per image and appends it to `$WORK/pruned`.
      Add to `tests/sandbox-image.bats` the case “oshbx prune” of `sandbox-image` “Removal of superseded images”.
      Add the case “A sandbox still runs from it” of “An image a sandbox still runs from stays” too.
      Also add “A prebuilt source” of “Prebuilt sources keep their images.”
      Set `MOCK_IMAGE_RM_FAIL` for the first command of each.
      Verify the three cases pass, and that “A prebuilt source” fails
      when `docker_driver_image_prune` lacks the condition on `from=` and `template=`.
      The scenario of `command-interface` “Usage” named “The option of prune” must still pass.
      `oshbx prune` says `nothing to prune` when there is no such image.
- [x] 1.4 Document the removal in `docs/reference.md` alone, in one sentence each.
      In the paragraph on `oshbx prune`, say that it also removes the images oshbx no longer uses.
      The section “The image” says that oshbx removes old images when a command ends.
      It also says that an image a sandbox still runs from remains until that sandbox no longer exists.
      The list of driver hooks gets `driver_image_prune`.
      Verify `hk check --all` passes on the file.

## 2. Real Docker

- [x] 2.1 Make `tests/image.sh` check the refusal the removal relies on (design 6).
      At the end of the loop over the stages of a base,
      the script creates a stopped container from the image built there.
      It checks that `docker image rm` of its tag fails.
      It removes the container afterwards.
      Verify `tests/image.sh` passes with a real Docker, and fails when that `docker image rm` has `-f`.
