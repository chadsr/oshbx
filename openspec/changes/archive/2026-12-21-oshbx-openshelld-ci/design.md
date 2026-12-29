# Design

## Context

See proposal.md for why.
The change builds on:

- **No run against a gateway is in the tree.**
  Only a run against the gateway a user gets from the package shows that oshbx works with it.
- **The suite calls mocks alone.**
  It's `bats --recursive tests`, so every file of bats under `tests/` runs in it.
  `verification` says that no test runs a real tool, and the change keeps it that way for the suite.
- **`tests/image.sh` is the one file under `tests/` that needs Docker.**
  It builds the chain as a script that names Docker alone, and stops at its first error.
  `tests/sandbox-image.bats` runs it through the mock Docker in its tests on arm64,
  and a scenario of `sandbox-image` cites its path.
- **CI has one workflow, `.github/workflows/ci.yml`.**
  `test-macos` runs under `if: github.event_name != 'pull_request'`.
  The workflow pins its actions by SHA, and `hk check --all` lints it with actionlint, zizmor and arbitre.
- **`openshelld` is the daemon of `ai-openshell/desktop`,** the gateway with the Docker,
  Podman and VM drivers linked in.
  It has no release of its own.
  The Debian and RPM packages of `ai-openshell/packages` install it beside the `openshell` command, from one build.
  That repository publishes one rolling release, the tag `prereleases`.
  Stable tags are to come.
- **The installer of the package takes two variables.**
  `VERSION=x.y.z` downloads from the release `vx.y.z`, and `CHANNEL=pre` from `prereleases`.
  The asset is `https://github.com/ai-openshell/packages/releases/download/<release>/openshell_amd64.deb`.
- **Upstream starts `openshelld` by hand** in `tasks/scripts/vm/conformance.sh` of `desktop`.
  It sets `OPENSHELL_COMPUTE_DRIVER`, `OPENSHELL_SERVER_PORT` and `OPENSHELL_LOCAL_TLS_DIR` in the environment.
  After a wait for the port, it runs `openshell gateway add https://127.0.0.1:17670 --local --name openshell`.
  The unit of the package runs
  `openshelld --config /etc/openshell/gateway.toml --config-dir ~/.config/openshell/gateway.d`.

## Goals / Non-Goals

**Goals:**

- Integration tests of bats, one file per area, to run by hand and in CI.
  They show oshbx works against the gateway a user gets from the package.
- The sandbox images checked by bats on Docker and on Podman, where `tests/image.sh` names Docker alone.
- A job that costs nothing on a pull request until a reviewer approves it.
- The same job runs before the merge of the pull request that can break it, a bump of the package.
- Renovate moves the pin of the package, as it does for each other dependency.

**Non-Goals:**

- A real harness in a sandbox of the gateway.
  `integration/gateway/` runs stub harnesses, and `integration/image/` checks the layers with the driver alone.
- The VM driver.
- A schedule, and a run on every commit of every pull request without an approval.
- One version of the `openshell` command for the lint and for this job.

## Decisions

```text
push to main   workflow_dispatch   pull request, after the approval of the environment `heavy-tests`
      \               |                        /
       \--------------|-----------------------/
                      v
   lint ----> test-gateway (a job of its own; it never waits for test-macos)
                1. the .deb of ai-openshell/packages, its digest checked
                2. ~/.config/openshell/gateway.d/90-ci.toml
                3. openshelld in the background, then a wait for 127.0.0.1:17670
                4. openshell gateway add https://127.0.0.1:17670 --local --name openshell
                5. make test-integration: integration/gateway/
                      v
             every test ok
```

### 1. The gateway comes from the package, not from a build

The job installs `openshell_amd64.deb` of `ai-openshell/packages`.
It brings the `openshell` command and `openshelld` from one build, which is the pair a user gets.
Upstream's rule is that a run never pairs two components of different commits, and the package satisfies it.

- [`openshell-gateway` of the releases of `ai-openshell/openshell`] → It has no driver built in.
- [Building `openshelld` from `ai-openshell/desktop` at a commit] → Upstream builds it in a Nix shell with cross
  toolchains.
  A cargo build on the runner is unproven and slow.
  The `openshell` command would also come from another build, the pin of mise.
- [The artifact `openshelld-x86_64-unknown-linux-gnu` of a workflow of `desktop`] → It belongs to another repository,
  which asks for a token.
  It also expires after a while.

### 2. The job downloads the package and checks its digest itself

One step does what the installer of the package does, without its script.
It runs `curl` for the `.deb` from the release.
It reads the digest that GitHub lists for the asset with `gh api`, and checks it with `sha256sum --check`.
Then it runs `sudo apt-get install`.
The release is `prereleases` while the pin is `pre`, and `v<pin>` after.

- [Running the installer of the package] → One line.
  It pipes `main` of another repository into a root shell, where the digest is what protects the package.

### 3. The pin is one variable of the job, and renovate moves it

`OPENSHELL_PACKAGE: pre` in the environment of the job in `ci.yml`.
In `renovate.jsonc`, a second manager of `custom.regex` reads the variable from `ci.yml` with the `github-releases`
datasource of `ai-openshell/packages`.
The job runs on the pull request of a new tag once a reviewer approves it (decision 4).

`pre` is not a version, so renovate has nothing to compare until upstream tags a release.
The first change to a tag is by hand.
From then on each new tag is a pull request.

- [The pin in `mise.toml`] → mise doesn't install a Debian package.
- [The URL of the `.deb` and a checksum in the workflow] → Renovate follows neither.

### 4. The job runs on a pull request behind the approval of an environment, as the job for macOS does

```yaml
environment: ${{ github.event_name == 'pull_request' && 'heavy-tests' || '' }}
```

with `needs: lint` alone: it never waits for `test-macos`.

`test-macos` gets the same line and loses its gate.
A pull request sees macOS too.
On a push to `main` and by `workflow_dispatch` the name is empty, and the job runs at once.
On a pull request the job waits until a required reviewer of the environment `heavy-tests` approves it.
That approval is the button, and one lets every job of the run that waits for it run.
A pull request that bumps the package is the one where the real gateway can refuse what oshbx sends.
Its reviewer approves the job before the merge.
The environment is created by hand with its reviewers: one that a workflow makes has no protection rule.

- [The gate of macOS alone, off on every pull request] → The author of a pull request never sees macOS before the merge.
  A bump merges blind, and `main` turns red when the package breaks oshbx.
- [Every pull request, without an approval] → Minutes on each commit, and the contract changes in few pull requests.
- [A label on the pull request of a bump] → A label isn't an approval, since anyone who can write adds it.
  The job also starts at the next commit.
- [A schedule] → The pin changes by pull request alone.

### 5. `openshelld` runs in the background, as upstream runs it by hand

The runner has no session of systemd for `systemctl --user`.
The job starts `openshelld` with the arguments of the unit of the package,
`--config /etc/openshell/gateway.toml --config-dir ~/.config/openshell/gateway.d`.
It also sets the variables that upstream sets by hand.
`OPENSHELL_COMPUTE_DRIVER` comes from the matrix (decision 9).
The others are `OPENSHELL_SERVER_PORT=17670` and `OPENSHELL_LOCAL_TLS_DIR`.
It waits for the port.
Then it registers the gateway with `openshell gateway add https://127.0.0.1:17670 --local --name openshell`
and sets `OPENSHELL_GATEWAY=openshell` for the integration tests.
When a step fails, the job prints the log of the daemon.

- [`systemctl --user start openshelld`] → The runner doesn't offer that session,
  and no test of upstream starts it that way.

### 6. One drop-in asks for Docker and for the configuration of the driver

`~/.config/openshell/gateway.d/90-ci.toml`,
in the form that the README of the package and the run by hand of upstream show:

```toml
[openshell]
version = 2

[openshell.gateway]
compute_driver = "<driver>"

[openshell.drivers.<driver>]
allow_driver_config = true
```

`<driver>` is the value of the matrix, which the step reads from `OPENSHELL_COMPUTE_DRIVER`
(decision 9).
oshbx sends the configuration of the driver for its volumes,
and the gateway takes it only when the one who runs the gateway allows it.

### 7. The runs are directories of bats outside `tests/`, with one file per area

`integration/` has `gateway/`, with a `test_helper.bash` and five files of bats, and `image/` (decision 10).
Each directory has the helper that bats loads by itself, with the guard of its run alone.
The files of `gateway/` find the registered gateway through the real folder of the configuration.
A test moves the folders of the configuration and the state of oshbx to a scratch folder of its own.
The first `rebuild` of the run builds the image from the bundled base alone.

- The files are outside `tests/`, and the suite doesn't run them or a real tool.
  `make test-integration` runs `bats --timing --jobs <n> --recursive --print-output-on-failure integration/gateway`.
  The tests run in parallel, across the files and within a file, and no test reads what another made.
- The areas are those of the suite, and the files take their names: `sandbox-lifecycle`, `push`, `pull`,
  `sandbox-volumes` and `sessions`.
  A failure in one area leaves the others alone, and a file runs by hand on its own.
- Each file loads `test_helper`, which loads the one of `tests/` and never calls `common_setup`.
  `setup_file` fails when a mock is first on `PATH`, when no gateway is registered or when the driver doesn't run.
  A file that skips would be a test that passes without running.
- `setup` builds the world of the test with a sandbox that's up,
  and a file whose area needs another start writes its own.
  `teardown` removes what the test made and fails when any of it is left. bats 1.14.0 runs it after a failed `setup`,
  and reports its failure as a failed test.
- `setup_file` builds the image once per run, in a world that goes at once, under a lock.
  The tests leave `rebuild` alone: it builds without the cache and gives the image another id,
  which makes oshbx replace every sandbox that exists.
  The sandbox of a test comes from a session of `once`, a plugin whose agent is `true`, which ends at once.
- The plugins `first`, `second` and `once` are stub harnesses,
  as `stub_harness` in `tests/test_helper.bash` writes them.
  `first` persists `/sandbox/first-keep`, and the first two meet through the files `up-first` and `go-first`.
- The plugin `stub` declares an extra checkout.
  It brings `profile.yaml`, a profile with an empty list of credentials and of endpoints,
  `id: oshbx-real-<file>-<number>`.
  That way no test meets the provider of another.
- `config` has `plugins=<driver> first second once stub` and `harness=first`.
  The driver is the bundled plugin of the matrix (decision 9), which `plugins=` turns on like the others.
- `oshbx setup` runs before the first `rebuild`. oshbx stops without a profile,
  and the gateway has to know the provider of each profile when oshbx creates a sandbox.
- The scratch folder is removed last, because its link is how the `openshell` command finds the gateway.

The other ways are listed below.

- [A script] → One run where a failure reports a line number instead of a scenario.
  Each check is written by hand, and a trap can only swallow what fails.
- [One file for every area] → A failure in one area stops or muddles the rest, and the file grows with each area.
- [A file of bats under `tests/`] → The suite runs it, and without a gateway it fails there or skips.
- [One directory for both runs] → `bats --recursive integration` builds the images in `test-gateway` too, on each leg.
  The guard of the gateway would also apply to files that don't need a gateway.

### 8. The jobs get bats from mise, and install five tools alone

The step of the integration tests is `make test-integration`,
which runs `bats --timing --jobs <n> --recursive --print-output-on-failure integration/gateway`. bats runs the tests in
parallel through GNU parallel, which the image of `ubuntu-latest` has.
`test-image` runs `make test-image`.
`ubuntu-latest` doesn't have bats.
Each job runs `jdx/mise-action`, the action of `lint`,
with `install_args: bats jq http:bats-support http:bats-assert http:bats-file`,
the five tools that `test-macos` installs.
`mise.toml` locks the version of each and exports `BATS_LIB_PATH`.
The action installs these five alone and puts the shims of mise on `PATH`,
so the `openshell` of the package stays the one the job runs.

- [`bats-core/bats-action`, as `test-unit` does] → These jobs took the version the action takes by default,
  and it has none.
  It asked the API of GitHub for the latest release with no token, and a run got a 403.

### 9. The job is a matrix over the drivers, and the files take the driver from one variable

```yaml
strategy:
  matrix:
    driver: [docker, podman]
```

`OPENSHELL_COMPUTE_DRIVER: ${{ matrix.driver }}` is in the environment of the job, and of `test-image` (decision 10).
It reaches the daemon and the drop-in
(decisions 5 and 6),
and the files of `integration/`, since `make test-integration` and `make test-image` run in the same environment.
The helpers of `integration/` read it into `DRIVER`, with `docker` when it's unset,
and every command of the driver goes through `"$DRIVER"`.
`plugins=` takes the plugin of the driver the same way.
The one command that differs is the read of the registry (decision 10).

The leg on `podman` gets a step before the daemon, with `if: matrix.driver == 'podman'`.
It starts `podman system service --time=0` in the background, for the user of the runner.
Then it waits up to 60 seconds for the socket, as the next step waits for the port.
`openshell-driver-podman` talks to the REST API of libpod over a Unix socket, and exits without one.
For rootless Podman, the README of the package gives `systemctl --user enable --now podman.socket`.
That is a session that the runner doesn't offer, as with the daemon (decision 5).
`oshbx rebuild` builds the image with the `podman` of that user.
The daemon has to see the same Podman.
The image of `ubuntu-latest` has Podman.
`gateway.toml` of the package has the table of the podman driver, with `sandbox_runtime_path`.

- [Podman with root] → The daemon runs as the user of the runner, who can't read `/run/podman/podman.sock`.
  The image that `oshbx rebuild` builds is in the store of that user.

### 10. The images are checked by bats on each driver, on every pull request

`tests/image.sh` becomes `integration/image/`: a `test_helper.bash` and `sandbox-image.bats`,
named after the area of the suite.
Its `setup_file` checks each digest for arm64 before it builds, then builds the chain once,
and its tests check the image.
`teardown_file` removes the images and the containers of the file.

- Every call goes through `"$DRIVER"` (decision 9), with two differences from the script.
  It passes no `--progress=plain`, which oshbx doesn't pass either.
  It reads the registry for arm64 with `buildx imagetools inspect --raw` on Docker and `manifest inspect` on Podman:
  the one place a file of `integration/` names a driver.
  The runner has skopeo, but a Mac with Docker Desktop doesn't.
- `test-image` stays on every pull request, as it is.
  The job has a matrix over the drivers, `OPENSHELL_COMPUTE_DRIVER`,
  the action for bats and the step for the API of Podman of decision 9.
  It runs `make test-image`.
- In `tests/sandbox-image.bats`, the test that runs the script calls the function of the helper
  for arm64 through the mock Docker, with the same assertions.

The other ways are listed below.

- [The script, with `docker` read from a variable] → It stays a script that stops at its first error, in `tests/`.
- [The images in `test-gateway`] → A Dockerfile that builds with Docker and not with Podman is found only
  after an approval.
  That is after its merge, and each leg builds the chain for nothing.
- [The leg on `podman` behind the approval] → The leg waits for a reviewer on each pull request,
  and the break is found late.

## Risks / Trade-offs

- [The prerelease changes under the pin `pre`] → A run isn't reproducible until upstream tags a release.
  A red run after a new prerelease is a finding about oshbx, not flakiness.
  Move the pin to the first tag.
- [The daemon of the package was never started with the drop-in and the variables of the job.
  The place of the certificate of the `openshell` command comes from the documents of upstream.] → The package gives
  them all.
  The keys, the variables and the arguments are those of the package itself.
  A check without a run reads them (task 1.2).
  The first run of the job shows the rest.
  A wrong key stops the daemon at its start, and its log is printed.
- [Rootless Podman on the runner was never tried with `openshelld`.
  That covers its API and the pull of the image of the supervisor.] → The leg on `podman` shows it in its first run.
  It prints the log of the daemon as the other leg does.
  Upstream installs this package on Ubuntu with rootless Podman in its own tests.
- [The profile `oshbx-real` has its form from `ProviderTypeProfile` in the source of upstream,
  where a credential and an endpoint are optional.
  It doesn't come from a run.] → The first run of the job shows whether `openshell profile lint`
  and `provider create` take it.
- [`integration/` moves `XDG_STATE_HOME` to its scratch folder.
  The `openshell` command may look for its certificate there.] → Link `openshell` from the real folder of the state into
  the scratch one.
  The files have such a link for the folder of the configuration.
- [The image is built once per run, without the cache, before the first test] → The first run shows the time.
- [The Dockerfiles of the base and of every layer use the syntax of BuildKit.
  Podman has not built them yet.
  The image has not run on rootless Podman of the runner.] → The leg on `podman` of `test-image` shows it.
  A red leg is a finding about the layers, as a red run after a new prerelease is one about oshbx.
- [Podman removes without `-f` the image of a container that never ran.
  The prune of oshbx relies on that refusal.] → The test of the refusal runs on Docker alone and says why.
  The prune of oshbx needs another way to keep that image on Podman.
- [Each leg of `test-image` has a runner of its own, on every pull request] → The legs run together,
  and the wall time is the same.
- [A call that hangs waits for the 15 minutes of the job,
  and no teardown runs] → Read the timings of the first run and set `BATS_TEST_TIMEOUT`.
- [Renovate waits seven days for a new tag, by `minimumReleaseAge`] → The same as for each other dependency.
- [The environment `heavy-tests` doesn't exist, or has no reviewer] → A workflow can make the environment itself,
  without a protection rule.
  Then the job runs without a gate.
  Create it with its reviewers by hand, before the first pull request.
- [An empty name for the environment,
  and the approval of a pull request from a fork.] → The documents of GitHub don't describe the first.
  For this gate, they don't mention the second either.
  The first runs show.
- [A new commit cancels the run that waits] → The jobs of the new run wait for a new approval.
- [The jobs aren't required checks] → A pull request can merge while they wait.
- [The lint uses the `openshell` command of the pin of mise.
  This job the one of the package] → The lint checks the fragments of the policy with the version oshbx develops
  against.
  The job checks the pair that users install.

## Migration Plan

Nothing to migrate.
To undo the change, delete `test-gateway`, `integration/`, the target `test-integration` and the matrix of `test-image`,
the manager of renovate and the environment of the two jobs, and put `tests/image.sh` back.

## Open Questions

- Why did `openshell sandbox delete` fail on Podman at the end of each file of the first run?
  → The teardown retries the delete and prints what it said.
  A failure after the retries points at the driver of upstream.
- Where does the `openshell` command of the package keep the certificate it needs for the gateway?
  Is that in the folder of the configuration or in the one of the state?
  → The first run of the job shows.
  If it's the state, the tests link it, as they link the configuration.
  The `openshell` command of 0.1.12 keeps the registration of a gateway in the folder of the configuration,
  in `gateways/<name>/metadata.json` and `active_gateway`, which the tests link.
- Does renovate list the dependency while the pin is `pre`, or report a value it can't read?
  → Either is fine until the pin is a version.
  The first run of renovate shows.
