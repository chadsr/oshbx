# Tasks

The files come first, because the job does no more than set a machine up and run them.
Apply after `oshbx-plugins-config-list`, which adds the line `plugins=` that the tests write.
The tasks that need Docker or Podman, or a run of the workflow, are checks of CI.
One is complete when its run on GitHub shows it.

## 1. The files

- [x] 1.1 Write `integration/gateway/`, outside `tests/`, with `test_helper.bash` and one file of bats per area.
  Each file loads `test_helper`.
  That helper loads the one of `tests/` and never calls `common_setup`.
  `setup_file` fails when a mock is first on `PATH`, when no gateway is registered or when the driver doesn't run.
  It then builds the image once per run, in a world that goes at once.
  `oshbx setup` there imports the profile and creates its provider.
  A `rebuild` under a lock builds the image from the bundled base alone and leaves a marker for the run.
  The tests leave `rebuild` alone.
  It builds without the cache and gives the image another id, which makes oshbx replace every sandbox that exists.
  `setup` gives each test a world in a scratch folder of its own.
  It has the folders of the configuration and the state of oshbx, with the configuration of `openshell` linked in.
  That way the command finds the registered gateway.
  The world has a repository in the SHA-256 format of git and a store for an extra checkout.
  Its plugins are `first`, `second` and `once`,
  stub harnesses as `stub_harness` and `write_plugin` in `tests/test_helper.bash` write them.
  The plugin `first` persists `/sandbox/first-keep`.
  `first` and `second` meet through the files `up-first` and `go-first`.
  The session of `once` runs `true` and ends at once.
  Its fourth plugin is `stub`, which declares the extra checkout.
  It brings `profile.yaml`, a profile with an empty list of credentials and of endpoints,
  `id: oshbx-real-<file>-<number>`.
  That way no test meets the provider of another.
  Its `config` has `plugins=<driver> first second once stub` and `harness=first`. oshbx stops without a profile,
  and it asks the gateway for the provider of each one when it creates a sandbox.
  Each world runs `oshbx setup` before it creates a sandbox.
  The driver is the value of `OPENSHELL_COMPUTE_DRIVER`, or `docker` when it's unset (decision 9).
  The helper keeps the command of the driver in `DRIVER`, and each file calls the driver through it alone.
  `setup` then creates the sandbox of the test with a session of `once`, which pushes and stops at its end,
  and starts it.
  A file whose area needs another start writes its own `setup`.
  The files and their tests:
  - `sandbox-lifecycle.bats`: `oshbx ls` names the sandbox of the checkout.
    `discard` keeps the saved state of the directory the agent persisted.
  - `push.bats`: `push` syncs the checkout, and the sandbox starts.
  - `pull.bats`: `pull` brings the commit the agent made in the sandbox through `openshell sandbox exec`.
  - `sandbox-volumes.bats`: a synced checkout and an extra checkout are plain directories that the agent can move.
    A file that git ignores stays on the host.
    `openshell sandbox download` fetches a file of the checkout.
    Then a sandbox created again after a `discard` brings back the directory the agent persisted.
  - `sessions.bats`: two sessions share one sandbox, and the last exit stops it.
  - `state.bats`: in a persisted directory, a link is dropped with a warning.
    A FIFO comes back as a plain file, and the modes are those of a copy.
    `stop`, then a session, saves the state, and `prune --state` removes it.
    Verify: `hk check --all` passes on the directory, and `grep -rnw docker integration` prints the mocks,
    the defaults of `DRIVER`, the `case` of 1.5 and the plugin `docker-mcp` alone.
- [x] 1.2 Check the step of the package against the release `prereleases`, with the package unpacked and not run.
  `curl` the `.deb` from the URL of the step.
  Read the digest of the asset from the API of the release, and check it with `sha256sum --check`.
  Read in the package what the job relies on: the `ExecStart` of the unit, the form of `gateway.toml`,
  and the keys and variables in `openshelld`.
  Verify: the digest matches, and `ExecStart` is the command of the step `Start the gateway`.
  `gateway.toml` has `[openshell]` with `version = 2` and `[openshell.drivers.docker]`.
  `strings` finds `allow_driver_config`, `compute_driver`, `OPENSHELL_COMPUTE_DRIVER`,
  `OPENSHELL_SERVER_PORT` and `OPENSHELL_LOCAL_TLS_DIR` in `openshelld`.
- [x] 1.3 Every test removes what it made.
  `teardown` ends a session that still runs through `go-first`, and waits for the session to go.
  It deletes the sandbox while the gateway lists it, and waits for its containers to go.
  It deletes the provider and the profile, and removes the scratch folder last.
  It fails when a sandbox, a volume, a container, a provider, a profile or the scratch folder is left.
  Verify: the run of 2.2 shows each `teardown` passing.
- [x] 1.4 Add `test-integration` to the `Makefile`: `$(BATS) integration/gateway`, with the `--jobs` of `make test`.
  The tests run in parallel, across the files and within a file, each with a world of its own.
  The image is built once per run, under a lock.
  Verify: on a machine without a gateway,
  `make test-integration` fails in `setup_file` of each file and doesn't skip a test.
  `make test` doesn't run a test of `integration/`.
- [x] 1.5 Write `integration/image/`, with `test_helper.bash` and `sandbox-image.bats`, from `tests/image.sh`.
  Each check of the script is a test, with the same assertions.
  `setup_file` fails when a mock is first on `PATH` or when the driver doesn't run.
  It checks each digest for arm64 before it builds, then builds the chain once.
  `teardown_file` removes the images and the containers of the file and fails when any is left.
  Every call goes through `"$DRIVER"` (decision 10).
  Point `test-image` of the `Makefile` at `bats --recursive --print-output-on-failure integration/image`.
  Its tests run in parallel under the same `--jobs`.
  Verify: `hk check --all` passes on the directory.
  On a machine without the driver, `make test-image` fails in `setup_file` and doesn't skip a test.
  `make test` doesn't run a test of `integration/`.
- [x] 1.6 In `tests/sandbox-image.bats`, the test that runs `tests/image.sh` calls the function of the helper
  for arm64 through the mock Docker.
  Delete `tests/image.sh`.
  Verify: `make test` passes, and no file names `tests/image.sh`.

## 2. The job

- [x] 2.1 In `.github/workflows/ci.yml`, add the job `test-gateway`
  (`Test (gateway)`)
  after `test-macos`: `needs: lint`, `runs-on: ubuntu-latest`, `timeout-minutes: 15`,
  `environment: ${{ github.event_name == 'pull_request' && 'heavy-tests' || '' }}`, as decision 4 says,
  and `env` with `OPENSHELL_PACKAGE: pre` and `OPENSHELL_GATEWAY: openshell`.
  Its `strategy` is a matrix over `driver: [docker, podman]`,
  and its `env` has `OPENSHELL_COMPUTE_DRIVER: ${{ matrix.driver }}`, as decision 9 says.
  A comment `TODO:` above `OPENSHELL_PACKAGE` says to set the first tagged release by hand,
  and it stays in the workflow after this change is archived.
  Its steps, in order:
  - The checkout, with `persist-credentials: false`.
  - `jdx/mise-action`, the action of `lint`,
    with `install_args: bats jq http:bats-support http:bats-assert http:bats-file`, as decision 8 says.
  - The package, as decision 2 says: `curl` the `.deb` from the release, `gh api` for the digest of the asset,
    `sha256sum --check`, `sudo apt-get install`.
    The step maps `pre` to the release `prereleases` and anything else to `v<OPENSHELL_PACKAGE>`,
    under the comment `# shortcut: pre is the channel until ai-openshell/packages tags a release, then pin the tag`.
  - The drop-in `~/.config/openshell/gateway.d/90-ci.toml` of decision 6.
  - The API of Podman, with `if: matrix.driver == 'podman'`, as decision 9 says.
    It runs `podman system service --time=0` in the background for the user of the runner.
    It then waits up to 60 seconds for its socket.
  - `openshelld` in the background with the arguments of the unit of the package and the variables of decision 5.
    Then a wait of up to 60 seconds for `127.0.0.1:17670`.
  - `openshell gateway add https://127.0.0.1:17670 --local --name openshell` and `openshell status`.
  - `make test-integration`.
  - With `if: failure()`: the log of the daemon.
    With `if: always()`: the daemon stopped.
  Verify: `hk check --all` passes, with actionlint, zizmor and arbitre on the workflow.
- [x] 2.2 The job passes in CI.
  A run started by `workflow_dispatch` on the branch passes `Test (gateway)` on each driver.
  Every test of `integration/` is `ok`, and none is skipped.
  The run also shows that `openshelld` takes the drop-in and the variables of the job.
  It also shows that the API of Podman answers the driver on the leg on `podman`.
  It shows whether `openshell gateway add` succeeds in the job,
  and whether `oshbx setup` takes the profile `oshbx-real`. design.md takes the answers under Risks
  and in Open Questions.
- [x] 2.3 The gate of the two jobs works in CI.
  The environment `heavy-tests` exists, with a required reviewer.
  `test-macos` has the line of `environment` of 2.1 in place of its `if:`,
  and GNU parallel among its packages of Homebrew.
  A pull request from the branch waits with `Test (gateway)` and `Test (macOS)`, and one approval runs both.
- [x] 2.4 In `.github/workflows/ci.yml`, give `test-image` the matrix over the drivers, `OPENSHELL_COMPUTE_DRIVER`,
  the action for bats and the step for the API of Podman of 2.1.
  It stays on every pull request and runs `make test-image`.
  Verify: `hk check --all` passes.
- [x] 2.5 `test-image` passes in CI on each driver.
  A pull request shows both legs green, and the leg on `podman` shows that every layer builds.
  The test of `image rm` without `-f` is skipped there, since Podman doesn't refuse.

## 3. Renovate

- [x] 3.1 In `renovate.jsonc`, add to `customManagers` an entry with `customType: "regex"`,
  `datasourceTemplate: "github-releases"` and `depNameTemplate: "ai-openshell/packages"`.
  It also has `managerFilePatterns: ["/^\\.github\\/workflows\\/ci\\.yml$/"]`
  and `matchStrings: ["OPENSHELL_PACKAGE: (?<currentValue>[^\\s]+)"]`.
  A comment of one line goes above it, as above the entry of hk.
  Verify: `hk check --all` passes, with biome on the file.
  The next run of renovate lists `ai-openshell/packages` in the Dependency Dashboard under `custom.regex`.
  It proposes nothing while the pin is `pre`.

## 4. The whole

- [x] 4.1 `hk check --all`, `make test` and `openspec validate oshbx-openshelld-ci --strict` pass.

## Workflow follow-up

- After the merge, the job runs on `main` by itself, the scenario `A push to `main``.
  Read that run.
- Read the next run of renovate: `ai-openshell/packages` is in the Dependency Dashboard under `custom.regex`,
  and nothing is proposed while the pin is `pre`.
- When `ai-openshell/packages` tags its first release, the pin moves to it by hand.
  The branch for `pre` in the step of the package goes too, as does its `shortcut:` comment.
  The `TODO:` above the pin is deleted then.
  The pull request that renovate opens next runs the job once a reviewer approves it.
- The first runs also give the timings.
  Set `BATS_TEST_TIMEOUT` in the target where a call can hang,
  and the limit of 30 minutes of `test-image` from its run on Podman.
- Archive the change.
