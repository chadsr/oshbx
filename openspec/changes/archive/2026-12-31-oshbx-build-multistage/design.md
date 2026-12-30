# Design

## Context

See proposal.md for the motivation.
The approach depends on these facts:

- oshbx is agnostic of the compute driver.
  The docker and the podman plugins share the hooks of `lib/oshbx/compute_driver.sh`.
  A driver plugin for a VM would share them too, since the engine that builds is the one the local gateway uses.
  The hook `driver_image_build` reads the chain (`CHAIN`, `CHAIN_DIRS`, `CHAIN_HASHES`, `INPUTS`, `IMAGE`, `REBUILD`).
  Today it runs one build per stage, tags each result and passes the tag to the next as `--build-arg BASE`.
- The `Dockerfile` of every bundled layer starts with `# syntax=…`, then `ARG BASE`,
  then its side stages and `FROM ${BASE}`.
  Their `COPY` lines are flags and words.
  None uses `ADD`, the JSON form, or `${BASE}` outside the `FROM` line.
  Side stages repeat their names across plugins: `package` in `claude`, `codex` and `openspec`,
  and `node-glibc` in `npm` and `openspec`.
- BuildKit resolves a stage by its name in `FROM`.
  It warns on a duplicate name.
  It caches a stage by its parent and its instructions.
  A throwaway build confirmed the behavior.
  Layers that each define `package` build once renamed.
  A change in an early stage leaves the side stages of later ones cached.
  And `ARG BASE=<stage>` before a `FROM ${BASE}` is refused as an empty base,
  so the stage is written in the `FROM` line itself.
- A `check_image CMD` line gives a command alone, and `oshbx_runs` runs `CMD --version` in the image.
  The `image_built` hook of a plugin is a function of the host, as `openspec_image_built`, which calls `oshbx_runs`.
- The mock `docker` and `podman` of the tests log the build as a line, and the entries of the context.

## Goals / Non-Goals

**Goals:**

- One build per chain on every driver, from one `Dockerfile` and one staging directory.
- The `Dockerfile` of a layer as it is: `ARG BASE`, `FROM ${BASE}`, its side stages and its files.
- A stop before the build, at the line, for a layer that oshbx can't write into the one `Dockerfile`.

**Non-Goals:**

- Cache mounts for `apk` and `npm`.
  They save about 10 seconds of a forced rebuild, since a build that isn't forced serves the side stages from the cache.
- Fewer round trips in a push.
  They are about 6 seconds over 40 calls, and a rework of the sync.
- A chain of independent layers merged into one image.
  The merge needs a command of the engine that the drivers don't share, and it loses the cache of the chain.

## Decisions

### One `Dockerfile`, written by oshbx, and one build

`docker buildx bake` chains targets without tags and in parallel, but it is a command of Docker alone.
Every engine builds a plain multi-stage `Dockerfile`, so oshbx writes it:

- `$WORK/build/layer-<i>/` has the files of stage `i`, copied with `cp_follow` as today,
  and the instructions file for the layer of a harness.
  The hash of the inputs (`stage_hash`) is taken from the source directories before the copy, as today.
- `$WORK/build/Dockerfile` has the `# syntax` line of the base, then the stages.
  The base is written first, and its last `FROM` becomes `layer-0`.
  A layer after it loses its `# syntax` and `ARG BASE` lines.
  Its `FROM ${BASE}` line becomes `FROM layer-<i-1> AS layer-<i>`.
  Its other stages, `FROM … AS name`, become `AS layer-<i>-name`, and so does every reference to them in the layer:
  `--from=name`, `--from name` and `from=name` of a `RUN --mount`.
  The sources of each `COPY` without `--from` get `layer-<i>/` in front.
- A layer whose `FROM ${BASE}` line gives its stage a name, `FROM ${BASE} AS final`, keeps `final` as a side stage.
  It gets an empty `layer-<i>` stage on top, and nothing that refers to `final` changes.
- The build is
  `engine build [--no-cache] [DRIVER_BUILD_ARGS…] --label oshbx.inputs=$INPUTS -t oshbx-sandbox $WORK/build`.
  The label is on the result alone, as today.

The frontend is the one of the base.
Its `# syntax` line is pinned by digest, and a `Dockerfile` has one line of that kind.

The hook contract doesn't change: `driver_image_build` reads the chain and builds.
The rewrite is in `compute_driver.sh`, beside the staging it replaces, which is where both driver plugins get it.

### What stops oshbx before the build

`ADD`, a `COPY` in JSON form, `${BASE}` outside the `FROM ${BASE}` line, and no `FROM ${BASE}` line in a layer.
No bundled layer uses any of them.
Each is a line that oshbx would have to parse further to rewrite right.
A rewrite that is wrong fails the build far from its cause,
or builds the wrong thing. oshbx stops before the build instead.
The message gives the file, the line and what to write instead, as a `COPY` with words or the `FROM ${BASE}` line.
Continuation lines are joined first, so a `COPY` over several lines is one.

### The base has no tag, and neither do the stages between it and the result

The base is the first stage.
A build that isn't forced serves it from the cache of the engine when its files didn't change.
That is what the tag `oshbx-base:<hash>` was for.
`oshbx rebuild` builds it again, as it does today.
The stages between the base and the final image never leave the build.
They don't need a tag, and nothing exports or imports them, which is the 60 seconds of chaining.
Pruning keeps to untagged images with the label.
An `oshbx-base:*` tag that an older oshbx left isn't looked for: `docker image rm` takes such a tag once.

### The checks in one call

`check_image` collects `git` and the `check_image` command of each conf.
It runs them in one `driver_image_run`: `sh -c` with one check per command, joined by `; `,
`<cmd> --version >/dev/null || { echo "oshbx: <cmd> --version does not run" >&2; exit 1; }`.
The host reads the line back and fails with the message of today, which gives the command.
Then `run_hook image_built` runs, as today.
The hooks still call `oshbx_runs` themselves,
since making them contribute a command would change `plugin-api` for one container start.
The hooks and the lines of the confs swap places, which shows only when a hook fails, since then the lines don't run.

### The hook of mise installs when something can have changed

`oshbx_mise` runs `mise trust` at each push, which is local and cheap.
It runs `mise install` when the checkout has a mise config and the `cksum` of the four configs
and `mise.lock` differs from an earlier one.
The earlier one is in `/sandbox/.local/share/mise/.oshbx-inputs`, written after the last install in that sandbox.
The record is beside the cache and not in it.
A replacement sandbox has none, and its first push installs.
That is what `bundled-plugins` asks: the cache brings the tools back, and the push adds what's missing.
A failed install doesn't write the record.
The next push tries again.
An offline flag of mise would hide the download that a new tool needs.
The record skips the install only when nothing it installs from changed.

The 29 seconds of today are `mise` resolving a tool against the network, which the sandbox doesn't have, at every push.
With the record that happens when a config changed, which is when the network is due.

## Risks / Trade-offs

- [The cache of the engine is pruned, and the base stage is built again] → Ten seconds,
  as a missing `oshbx-base` tag was today.
- [A third-party layer uses a form that oshbx refuses] → It stops before the build, with the file, the line and the fix.
  The forms are documented where a layer is described.
- [The parallelism of the side stages is the engine's] → The result doesn't depend on it.
  The stages of the chain are a line, and the side stages are independent in any engine.
- [A forced rebuild runs every stage] → As today,
  with the side stages of all layers overlapping instead of waiting for their turn.
  That is about 95 seconds against 170 on the measured chain.
- [A `# syntax` line of a layer is dropped] → The base's is pinned, and the layers build on the base.
  A layer that needs a newer frontend sets it in the `Dockerfile` of the base.

## Migration Plan

Nothing to do for the image.
The next build writes one `Dockerfile`, and the label is the same.
Tags `oshbx-base:*` and `oshbx-tmp-*` that an older oshbx left go by hand once.
