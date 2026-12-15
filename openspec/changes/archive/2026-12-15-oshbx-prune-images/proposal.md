# Proposal

## Why

Every build of a new base leaves a tag `oshbx-base:<hash>` that nothing removes,
and whenever `oshbx-sandbox` moves to a new build, the image before it stays without a tag.
`oshbx prune` removes sandboxes and volumes, never images, so `docker images` gathers rows of oshbx that nothing uses,
one more with each upgrade that touches the base.
The README's uninstall step says to remove them by hand. oshbx knows which ones it still needs
and can remove the others itself. oshbx knows which ones it still needs and can remove the others itself.

## What changes

- oshbx removes the images it no longer uses when a command that knows the chain ends, and in `oshbx prune`.
  That covers every tag of `oshbx-base` but the one with the base's current hash.
  It also covers every image without a tag that has the label `oshbx.inputs`,
  the final images of former chains. every tag of `oshbx-base` but the one with the base's current hash,
  and every image without a tag that carries the label `oshbx.inputs`, which are the final images of former chains.
- An image a sandbox still runs from stays, since Docker refuses to remove it while that sandbox exists,
  and a later command removes it.
- `oshbx prune` names the images it removes.
  The removal at the end of a command is silent.
- With `from=` or `template=` in `config`, oshbx leaves every image alone.
- `tests/image.sh` asserts that Docker refuses to remove an image a stopped container uses, which the removal relies on.

Nothing is **BREAKING**: no command, option, or name changes.

## Capabilities

### New capabilities

None.

### Modified capabilities

- `sandbox-image`: new requirements for the removal of the images of former chains at the end of a command
  and in `oshbx prune`.
  An image that a sandbox still runs from stays,
  and with a prebuilt source oshbx leaves every image alone. at the end of a command and in `oshbx prune`,
  keeps the image a sandbox still runs from, and removes none with a prebuilt source.

## Impact

- **Code:** `plugins/docker/plugin.sh` removes the images, at the end of a command and in a new driver hook,
  `driver_image_prune`.
  `prune()` in `lib/oshbx/sync.sh` calls that hook once it has deleted its sandboxes.
- **Tests:** the Docker mock in `tests/bin/docker` learns images without a tag and `image ls`.
  `tests/sandbox-image.bats` gains a test per scenario, and one assertion widens,
  since a second `docker image rm` appears.
  `tests/image.sh` gains the check of Docker's refusal.
- **Documentation:** `README.md`, `docs/reference.md` and `plugins/docker/README.md` say what's removed and when.
- **`oshbx prune` needs the chain:** it computes the base's hash to know which tag to keep.
  A missing base or a layer without a `Dockerfile` now stops it after it has handled its sandboxes,
  with the remedy it gives everywhere. so a missing base or a layer without a `Dockerfile` now stops it,
  after its sandboxes were handled, with the remedy it gives everywhere.
- **What it doesn't free:** little disk.
  Old and new images share layers, and Docker also keeps its build cache.
- **Risk:** the refusal of Docker alone guards a sandbox that still runs from the old image and may hold unsynced work.
  and may hold unsynced work.
  The OpenShell Docker driver isn't verified to keep a container for a stopped sandbox. design.md says how to check
  and what to fall back to. design.md says how to check and what to fall back to.
