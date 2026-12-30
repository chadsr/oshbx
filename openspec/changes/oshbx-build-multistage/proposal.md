# Proposal

## Why

A chain of a base and nine layers runs ten builds, one after the other.
Each stage between the base and the final image gets a tag.
Its build exports it, and the next build imports it again.
On one repository, `oshbx rebuild` spends 170 seconds in the builds.
About 60 of them are that chaining alone.
Each build exports its layers for 4 to 11 seconds, and the next imports them for 1 to 7.
The stages of the plugins that install packages with `npm` can't overlap with the chain.
Then the checks of the image start one container per check, one after the other.
In one profile, the hook of mise takes 29 seconds of a 38-second `oshbx push`.
It runs `mise install` at each push although every tool is installed,
and a tool uses a network that the sandbox doesn't have.

## What Changes

- oshbx writes one `Dockerfile` for the chain, with a stage per layer, and runs one build of the driver.
  The `Dockerfile` of a layer keeps its form.
  It starts with `ARG BASE` and `FROM ${BASE}`. oshbx replaces that line with the stage of the layer before it.
  It renames the other stages of the layer and what refers to them.
  It also prefixes the sources of the `COPY` lines with the directory of the layer.
- **BREAKING** for a `Dockerfile` that oshbx can't write into the one `Dockerfile`: `ADD`, a `COPY` in JSON form,
  `${BASE}` outside its `FROM ${BASE}` line,
  or no `FROM ${BASE}` line in a layer. oshbx stops before the build and gives the file and the line.
  No bundled layer does any of it.
- The base has no tag of its own, and the stages between the base and the final image have none either.
  The build cache of the driver serves the base when its files didn't change.
  Tags `oshbx-base:<hash>` that an older oshbx left go by hand once.
- `git --version` and the `check_image` line of every conf run in one container.
  The `image_built` hooks follow.
- The hook of mise runs `mise install` when the mise config
  or the lock file of the checkout differs from the last install in that sandbox.
  It runs `mise trust` at each push.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sandbox-image`: one build for the chain.
  The base has no tag of its own, and neither do the stages between it and the result.
  Pruning removes untagged images with the label alone.
  The checks of the image run in one call.
  A `Dockerfile` oshbx can't combine stops oshbx.
  A layer keeps its stages and files apart from those of the other layers.
- `bundled-plugins`: the hook of mise installs when the config of the repository changed.

## Impact

- Code: `lib/oshbx/compute_driver.sh`
  (the one build, pruning, the checks in one call),
  `lib/oshbx/lifecycle.sh` (`check_image`) and `plugins/mise/sandbox.sh`.
- Tests: the mock `docker` and `podman` read a build without `--build-arg BASE`.
  The tests that count builds or match one `docker run` per check change.
  New tests cover the staging rules, the refused `Dockerfile` and the hook of mise.
- Docs and skills: `docs/src/writing-a-plugin.md`, `skills/oshbx-plugin/SKILL.md` and `docs/src/plugins/mise.md`.
- Not in this change: cache mounts for `apk` and `npm`.
  They save about 10 seconds of a forced rebuild alone and nothing otherwise.
  Fewer round trips in a push are out too, about 6 seconds over 40 calls, since that reworks the sync.
