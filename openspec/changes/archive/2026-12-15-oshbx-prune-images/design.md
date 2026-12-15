# Design

## Context

See proposal.md for why.
What shapes the approach:

- `plugins/docker/plugin.sh` owns everything about images.
  The core reaches it through driver hooks alone (`driver_call`),
  and the exit trap `cleanup()` in `oshbx` already calls `driver_image_cleanup` when any command ends.
- A command knows the chain once `chain_inputs` ran: a session that starts, fresh or joining, and `rebuild`.
  `oshbx prune` knows no chain.
- Three kinds of image come out of a build.
  The base is tagged `oshbx-base:<hash of its files>` and built again only when that hash changes.
  The stages in between carry `oshbx-tmp-<pid>-<n>` and are removed with their tags.
  The final image is tagged `oshbx-sandbox` and labeled `oshbx.inputs`.
  Only the final carries that label, except when the base is the only stage and is built as the final.
- A sandbox runs from the image it was created with.
  Once a new image is built, the sandbox is replaced at its next start, after its pull.
  Until then it needs the old one.
- Docker refuses to remove an image that a container uses, stopped or running.
  With `-f` it removes one that a stopped container uses.
- `tests/bin/docker` keeps an image as a file named after its tag, holding its label and an id.
  It has no `image ls`, and an overwritten tag leaves nothing behind.
- `oshbx` runs under `set -euo pipefail`, the exit trap included.

## Goals / Non-Goals

**Goals:**

- An image of oshbx outlives no sandbox that needs it, without a hand.
- A sandbox that holds unsynced work keeps the image it starts from.
- The tests keep reading the images of the mock as files.

**Non-Goals:**

- Freeing disk.
  The layers an old image shares with the new one stay, and so does the build cache of Docker.
- Removing what is not oshbx's: no `docker image prune` and no `docker builder prune`.
- Rebuilding fewer stages when one layer changes, by keying every stage by its hash.
- Changing the names of the images.

## Decisions

### 1. The removal runs when a command ends, not after the build

`docker_driver_image_cleanup` calls `docker_images_prune` when `CHAIN_HASHES` is set.
It says nothing.

- After `check_image` would be too early: the sandbox that is about to be replaced still runs from the previous image,
  so its removal would fail in the common case and wait for `oshbx prune`.
- Only after a command that built would miss the sandbox that another command replaces or discards later.
  That command is the one that frees the image.
- The condition on `CHAIN_HASHES` is one test and covers every command that knows the chain.
  The other commands keep their exit as it is.
- It is silent because the output of a session should not end with lines about Docker.
  `oshbx prune` reports instead (decision 4).

### 2. A superseded image is found by its name or its label, not remembered

- Base: `docker image ls oshbx-base --format '{{.Tag}}'`, and every tag but `CHAIN_HASHES[0]` goes.
- Final: `docker image ls --filter dangling=true --filter label=oshbx.inputs --format '{{.ID}}'`.
  An image without a tag and with that label is a final image of a former chain that no build points to any more.

Alternatives:

- Record the id of the previous final image in a file under the state directory.
  That is a second source of truth to keep in step, and the label already marks what oshbx built.
- Tag the final image with its inputs too, `oshbx-sandbox:<inputs>`, and remove the other tags.
  That puts two rows in `docker images` for one image, and the names are not this change's to change.
- List images without a tag and no label filter.
  That reaches the images of other projects.

### 3. Removal is never forced

`docker image rm` runs without `-f`.
The refusal of Docker is what keeps the image of a sandbox that still exists,
and that sandbox may hold work nobody pulled.
A refused removal is skipped, not reported: the next command tries again.
The base tags need no such care, since no sandbox is created from a base that is not the final image.

### 4. `oshbx prune` computes the chain and calls one hook

`prune()` runs `chain_stages` and `chain_inputs`, then `driver_call driver_image_prune`,
a new optional hook of a driver, after its sandboxes are deleted and before its last line.
The hook prints `pruned image: <tag or id>` for each image and appends it to `$WORK/pruned`,
so `oshbx prune` does not say that there was nothing to prune.
With `from=` or `template=` in `config` there is no chain and no call.

Alternatives:

- Let the exit trap do it and say nothing.
  A command whose only effect is invisible is a poor command.
- A variable the plugin sets and the core reads.
  It couples the core to one plugin's names.
- A status from the hook that means "nothing removed".
  Every other hook uses its status for failure.

A chain that does not resolve stops `oshbx prune` with the remedy it gives everywhere, after its sandboxes were handled.
Computing it in a subshell to skip it on failure is not possible: the stop is an exit,
and the hashes would not come back.

### 5. The mock keeps images without a tag, and refuses on request

- `build` moves the file of a labeled tag it overwrites to `images/dangling/<id>`.
- `image rm` of an id fails while `MOCK_IMAGE_RM_FAIL` is set, as Docker does for an image a container uses.
  Otherwise it removes the file, and the directory `dangling` with it when that is empty,
  so that a test still finds only tags there.
- `image ls` accepts the two forms of decision 2 and calls anything else unsupported,
  so a third form fails the tests instead of passing them.

### 6. `tests/image.sh` checks the refusal the removal relies on

With a real Docker, it creates a stopped container from the image it built, checks that `docker image rm` fails,
and removes the container.
The unit tests run against the mock, so this is the only place where the behavior of Docker itself is asserted.

## Risks / Trade-offs

- [The OpenShell Docker driver may keep no container for a stopped sandbox,
  so Docker would let go of an image that sandbox still needs to start] → Before a release,
  with a real Docker and OpenShell: build, change a layer,
  and check that the previous image stays while the old sandbox exists and goes once it is replaced.
  If it does not hold, drop the listing of the images without a tag from `docker_images_prune`
  and keep the removal of the base tags.
- [`oshbx prune` now stops on a chain that does not resolve] → It happens after its sandboxes were handled,
  with the usual remedy.
  The same fault stops every session already.
- [Little disk is freed] → The gain is a `docker images` without rows of oshbx that nothing uses.
  The proposal says so.
- [Two commands end together and remove the same image] → The second `docker image rm` fails and is skipped.
- [A loop that ends in a failed removal would end oshbx under `set -e`] → Every loop of `docker_images_prune` ends in
  `continue` or in `printf`.

## Migration Plan

None.
The first command with the new version removes what earlier versions left behind.
Nothing is built again and no sandbox is replaced, since the image and its id do not change.
Rolling back is a revert: an older version builds a base again when it needs a tag that was removed,
from the cache of Docker.
