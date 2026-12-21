# Design

## Context

See proposal.md for why.
The facts behind the approach:

- `plugins/docker/plugin.sh` owns everything about images.
  The core calls it through driver hooks alone (`driver_call`),
  and the exit trap `cleanup()` in `oshbx` already calls `driver_image_cleanup` when any command ends.
- A command knows the chain once `chain_inputs` ran, in a session that starts fresh or joins and in `rebuild`.
  `oshbx prune` has no chain.
- A build produces images of three kinds.
  The base has the tag `oshbx-base:<hash of its files>`. oshbx builds it again when that hash changes
  and at no other time.
  The intermediate stages have the tag `oshbx-tmp-<pid>-<n>`, and oshbx removes them with their tags.
  The final image has the tag `oshbx-sandbox` and the label `oshbx.inputs`.
  The final image alone has that label, except when the base alone is the stage and oshbx builds it as the final.
- A sandbox runs from the image of its creation.
  When a new image exists, the next start of the sandbox replaces it, after its pull.
  Until then it needs the old one.
- Docker refuses to remove an image that a container uses, stopped, or running.
  With `-f` it removes one that a stopped container uses.
- `tests/bin/docker` keeps an image as a file named after its tag, holding its label, and an id.
  It has no `image ls`, and the file of an overwritten tag doesn't remain.
- `oshbx` runs under `set -euo pipefail`, the exit trap included.

## Goals / non-goals

**Goals:**

- Without a hand from the user, each image of oshbx remains as long as a sandbox needs it.
- A sandbox that holds unsynced work keeps the image it starts from.
- The tests keep reading the images of the mock as files.

**Non-goals:**

- Freeing disk.
  The layers an old image shares with the new one stay, and so does the build cache of Docker.
- Removing what's not oshbx's: no `docker image prune` and no `docker builder prune`.
- Rebuilding fewer stages when one layer changes, by keying every stage by its hash.
- Changing the names of the images.

## Decisions

### 1. The removal runs at the end of a command, not after the build

`docker_driver_image_cleanup` calls `docker_images_prune` when `CHAIN_HASHES` has a value.
It says nothing.

- A call after `check_image` comes too soon:
  the sandbox that is about to get a replacement still runs from the previous image,
  so its removal would fail in the common case and wait for `oshbx prune`.
- A call after a command that built and nowhere else would miss the sandbox that another command replaces
  or discards later.
  That command is the one that frees the image.
- The condition on `CHAIN_HASHES` is one test and holds for each command that knows the chain.
  The other commands keep their exit as it is.
- It's silent because the output of a session shouldn't end with lines about Docker.
  `oshbx prune` reports instead (decision 4).

### 2. The name or the label of a superseded image identifies it

- Base: `docker image ls oshbx-base --format '{{.Tag}}'`, and every tag but `CHAIN_HASHES[0]` goes.
- Final: `docker image ls --filter dangling=true --filter label=oshbx.inputs --format '{{.ID}}'`.
  An image without a tag and with that label is a final image of a former chain.
  That chain has no build any more.

Alternatives:

- Record the id of the previous final image in a file under the state directory.
  That is a second source of truth to keep in step, and the label already marks what oshbx built.
- Tag the final image with its inputs too, `oshbx-sandbox:<inputs>`, and remove the other tags.
  That puts two rows in `docker images` for one image, and the names aren't this change's to change.
- List images without a tag and no label filter.
  That lists the images of other projects too.

### 3. Removal is never forced

`docker image rm` runs without `-f`.
The refusal of Docker is what keeps the image of a sandbox that still exists,
and that sandbox may hold work nobody pulled. oshbx skips a refused removal without a message:
the next command tries again.
The base tags don't need such care, since oshbx creates a sandbox from the final image alone and never from a base.

### 4. `oshbx prune` computes the chain and calls one hook

`prune()` runs `chain_stages` and `chain_inputs`, then `driver_call driver_image_prune`,
a new optional hook of a driver, after the deletion of its sandboxes and before its last line.
The hook prints `pruned image: <tag or id>` for each image and appends it to `$WORK/pruned`,
so `oshbx prune` doesn't say that there was nothing to prune.
With `from=` or `template=` in `config` there is no chain and no call.

Alternatives:

- Let the exit trap do it and say nothing.
  A command whose one effect is invisible is a poor command.
- A variable the plugin sets and the core reads.
  It makes the core depend on the names of one plugin.
- A status from the hook that means “nothing removed.”
  The other hooks use their status for failure alone.

A chain that doesn't resolve stops `oshbx prune` with the remedy it gives everywhere,
after the deletion of its sandboxes.
Computing it in a subshell to skip it on failure isn't possible: the stop is an exit,
and the hashes would not come back.

### 5. The mock keeps images without a tag, and refuses on request

- `build` moves the file of a labeled tag it overwrites to `images/dangling/<id>`.
- `image rm` of an id fails while `MOCK_IMAGE_RM_FAIL` has a value, as Docker does for an image a container uses.
  Otherwise it removes the file, and the directory `dangling` with it when that is empty,
  so that a test finds tags there alone.
- `image ls` accepts the two forms of decision 2 and calls anything else unsupported.
  A third form fails the tests instead of passing them.

### 6. `tests/image.sh` checks the refusal the removal relies on

With a real Docker, it creates a stopped container from the image it built and checks that `docker image rm` fails.
Then it removes the container.
The unit tests run against the mock, so this file alone asserts the behavior of Docker itself.

## Risks / trade-offs

- [Without a container for a stopped sandbox in the OpenShell Docker driver,
  Docker would let go of an image that sandbox still needs to start] → Before a release,
  with a real Docker and OpenShell: build after a change to one layer and check that the previous image remains
  while the old sandbox exists and goes once it has a replacement.
  When that check fails, drop the listing of the images without a tag from `docker_images_prune`
  and keep the removal of the base tags.
- [`oshbx prune` now stops on a chain that doesn't resolve] → It happens after the deletion of its sandboxes,
  with the usual remedy.
  The same fault stops every session already.
- [Little disk comes free] → The gain is a `docker images` without rows of oshbx that nothing uses.
  The proposal says so.
- [Commands end together and remove the same image] → The second `docker image rm` fails, and oshbx skips it.
- [A loop that ends in a failed removal would end oshbx under `set -e`] → Every loop of `docker_images_prune` ends in
  `continue` or in `printf`.

## Migration plan

None.
The first command with the new version removes what earlier versions left behind.
The image and its id remain as before, so nothing needs a build again and each sandbox keeps its image.
Rolling back is a revert: an older version builds a base again when it needs a tag that oshbx has removed,
from the cache of Docker.
