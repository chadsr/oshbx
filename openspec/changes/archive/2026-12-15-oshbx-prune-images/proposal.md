# Proposal

## Why

Every build of a new base leaves a tag `oshbx-base:<hash>` that nothing removes,
and whenever `oshbx-sandbox` moves to a new build, the image before it stays without a tag.
`oshbx prune` removes sandboxes and volumes, never images, so `docker images` gathers rows of oshbx that nothing uses,
one more with each upgrade that touches the base.
Removing them by hand is what the README's uninstall asks for;
oshbx knows which ones it still needs and can remove the others itself.

## What Changes

- oshbx removes the images it no longer uses when a command that knows the chain ends, and in `oshbx prune`:
  every tag of `oshbx-base` but the one with the base's current hash,
  and every image without a tag that carries the label `oshbx.inputs`, which are the final images of former chains.
- An image a sandbox still runs from stays, since Docker refuses to remove it while that sandbox exists,
  and a later command removes it.
- `oshbx prune` names the images it removes.
  The removal at the end of a command is silent.
- With `from=` or `template=` in `config`, oshbx removes no image.
- `tests/image.sh` asserts that Docker refuses to remove an image a stopped container uses, which the removal relies on.

Nothing is **BREAKING**: no command, option or name changes.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sandbox-image`: new requirements that oshbx removes the images of former chains,
  at the end of a command and in `oshbx prune`, keeps the image a sandbox still runs from,
  and removes none with a prebuilt source.

## Impact

- **Code:** `plugins/docker/plugin.sh` removes the images, at the end of a command and in a new driver hook,
  `driver_image_prune`.
  `prune()` in `lib/oshbx/sync.sh` calls that hook after its sandboxes are deleted.
- **Tests:** the Docker mock in `tests/bin/docker` learns images without a tag and `image ls`.
  `tests/sandbox-image.bats` gains a test per scenario, and one assertion widens,
  since a second `docker image rm` appears.
  `tests/image.sh` gains the check of Docker's refusal.
- **Documentation:** `README.md`, `docs/reference.md` and `plugins/docker/README.md` say what is removed and when.
- **`oshbx prune` needs the chain:** it computes the base's hash to know which tag to keep,
  so a missing base or a layer without a `Dockerfile` now stops it, after its sandboxes were handled,
  with the remedy it gives everywhere.
- **What it does not free:** little disk.
  Old and new images share layers, and the build cache of Docker stays.
- **Risk:** Docker's refusal is the only guard for a sandbox that still runs from the old image
  and may hold unsynced work.
  The OpenShell Docker driver is not verified to keep a container for a stopped sandbox;
  design.md says how to check and what to fall back to.
