# Tasks

## 1. One build for the chain

- [x] 1.1 In `tests/bin/docker` and `tests/bin/podman`,
  make the mock of a build copy the `Dockerfile` of its context into the log,
  one line as `<engine> build Dockerfile: <line>`.
  Make it list the entries of each `layer-<i>` directory in order, as `<engine> build context: layer-<i>/<entry>`.
  Make it read the instructions file from the directory of the harness layer.
  Verify that both mocks are executable.
- [ ] 1.8 Run `make test` before any change to the code, as a baseline for the failures that show up later.
  Not run: the new mock alone changes the log of every build.
  A failure is attributed instead by its test on `HEAD` in a worktree.
- [x] 1.2 In `lib/oshbx/compute_driver.sh`, replace `compute_driver_stage_build`.
  Stage every stage into `$WORK/build/layer-<i>/`.
  Write `$WORK/build/Dockerfile` from the `# syntax` line of the base, the last `FROM` of the base as `layer-0`,
  and each layer's `FROM ${BASE}` as `FROM layer-<i-1> AS layer-<i>`.
  Make `compute_driver_image_build` run one build with `--label oshbx.inputs` and `-t "$IMAGE"` on it.
  Drop `oshbx-base`, `oshbx-tmp-*`, `--build-arg BASE`, the `BUILDKIT_DOCKERFILE_CHECK` argument,
  `DRIVER_TMP_TAGS` and `compute_driver_rm_tmp_tags`.
  Verify that the new test
  `sandbox-image: One build for the chain (One build): the driver builds once, and the Dockerfile has the stages of the chain in order`
  passes.
- [x] 1.3 In `lib/oshbx/compute_driver.sh`,
  write a layer whose `FROM ${BASE}` line gives its stage a name as a side stage under an empty `layer-<i>` stage.
  Verify that the new test
  `sandbox-image: One build for the chain (A layer that names its stage): a FROM ${BASE} AS final line keeps its name as a side stage`
  passes.
- [x] 1.4 In `lib/oshbx/compute_driver.sh`, stop before the build a `Dockerfile` with `ADD`, a `COPY` in JSON form,
  `${BASE}` outside its `FROM ${BASE}` line, or no `FROM ${BASE}` line.
  The message gives the file, the line and what to write instead.
  Verify that the new test
  `sandbox-image: Checks before the first build (A Dockerfile oshbx can't combine): each of the four forms stops before any build`
  passes, with no `docker build` in the log.
- [x] 1.5 In `lib/oshbx/compute_driver.sh`, rename the other stages of a layer to `layer-<i>-<name>`, with `--from=<name>`,
  `--from <name>` and `from=<name>` in the layer.
  Join continuation lines first.
  Prefix the sources of a `COPY` without `--from` with `layer-<i>/`.
  Verify that the new tests
  `sandbox-image: A layer keeps its own stages and files (Two layers with a package stage): the Dockerfile renames the stages and what refers to them`
  and `(Two layers with a profile.sh): each COPY takes the file of its layer` pass on the logged `Dockerfile`.
- [x] 1.6 In `lib/oshbx/compute_driver.sh`, make `compute_driver_images_prune` remove untagged images with the label alone.
  Remove the `oshbx-base` listing from `tests/bin/docker` and `tests/bin/podman`.
  Verify that `sandbox-image: Removal of superseded images (After a build)`,
  `(The base changed)` and `(oshbx prune)` pass,
  and that `tests/plugin-api.bats` no longer asserts `image ls oshbx-base`.
- [x] 1.7 Verify that `make test-image` builds every bundled layer through the one `Dockerfile` on Docker,
  and that the binaries of the tools run in the image.

## 2. Rebuild and the checks

- [x] 2.1 Verify that the test
  `sandbox-image: Rebuild (No cache): the driver's one build gets --no-cache, the sandbox is created, and no harness runs`
  passes.
  Update `tests/configuration.bats` to the one build with `--no-cache`.
- [x] 2.2 In `lib/oshbx/lifecycle.sh`, make `check_image` collect `git --version`
  and the `check_image` command of every conf.
  It runs them in one `driver_image_run`.
  It fails with the message of today for the command that didn't run.
  Then it runs the `image_built` hooks.
  Verify that the new test
  `sandbox-image: Checks before the first use (One run): git --version and every check_image command run in one call, before any image_built hook`
  passes, and that `(A tool doesn't run)` and `(The check of a conf)` pass.
- [x] 2.3 Update the tests that match one `docker run … <cmd> --version` per check to the one call,
  in `tests/bundled-harnesses.bats`, `tests/bundled-plugins.bats`,
  `tests/sandbox-image.bats` and `tests/plugin-api.bats`.
  Verify that `make test` passes.

## 3. The hook of mise

- [x] 3.1 In `plugins/mise/sandbox.sh`, run `mise trust` at each push.
  Run `mise install` when the `cksum` of the four configs
  and `mise.lock` differs from `/sandbox/.local/share/mise/.oshbx-inputs`,
  and write that file after an install that succeeded.
  Verify that the tests
  `bundled-plugins: The tools of a repository (Nothing changed): the second push runs mise trust and no mise install`,
  `(A config changed): a changed mise.toml or mise.lock runs mise trust && mise install`,
  `(A replacement sandbox): the first push into a new sandbox runs mise trust && mise install` and
  `(It fails): a failed install leaves no record` pass on the log of the mock `mise`.

## 4. Docs and skills

- [x] 4.1 In `docs/src/writing-a-plugin.md` and `skills/oshbx-plugin/SKILL.md`,
  say that oshbx builds the chain as one `Dockerfile` and one build.
  Say that a layer keeps `ARG BASE` and `FROM ${BASE}`,
  and that its side stages and files stay apart from those of the other layers.
  Say which four forms stop oshbx before the build.
  Verify that `mise exec -- hk check --all` passes.
- [x] 4.2 In `docs/src/plugins/mise.md`, say when a push runs `mise install`, and where the record of the last install is.
  Verify that `mise exec -- hk check --all` passes.

## 5. Integration checks

- [ ] 5.1 Run `make test`, `make test-image` and `make test-integration`, and verify that they pass.
  `make test` and `make test-image` pass here.
  Not run here: `make test-integration`, which CI runs on the pull request.
- [x] 5.2 With a scratch `XDG_CONFIG_HOME` whose `oshbx/config` turns on the bundled plugins,
  and a scratch `XDG_STATE_HOME`, run `./oshbx rebuild` on a repository with a mise config.
  Verify in the trace that the driver builds once, in under 100 seconds.
  Verify that `./oshbx push` takes under 10 seconds once the tools of mise are installed.
  Measured with the `docker` and `mise` plugins and one harness plugin: the driver built once,
  in 5.4 seconds without a cache, and `./oshbx rebuild` took 14.4 seconds.
  The first `./oshbx push` installed the tool and took 25.3 seconds, and the second took 4.4 seconds.
