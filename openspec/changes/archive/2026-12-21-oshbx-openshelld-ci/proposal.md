# Proposal

## Why

The tests call a mock `openshell`, so nothing in the repository shows that oshbx works against the real gateway.
`tests/image.sh` runs a real tool from inside `tests/`, as a script that names Docker alone.
The gateway to try is now `openshelld`: it comes with the drivers built in,
and it's in the packages of `ai-openshell/packages`.
A run takes minutes, so it has no place on every commit of every pull request.

## What Changes

- **Integration tests of bats that run oshbx against the real gateway.**
  `integration/gateway/` contains one file per area, outside `tests/`, and `make test-integration` runs them.
  The areas are `sandbox-lifecycle`, `push`, `pull`, `sandbox-volumes` and `sessions`.
  On a scratch repository, with stub harnesses, each test has a sandbox of its own and runs in parallel.
  The suite keeps its mocks and doesn't run them.
- **A job of its own, behind an approval on a pull request.**
  `Test (gateway)` in the workflow of CI.
  It runs on a push to `main` and by `workflow_dispatch`, as the job for macOS does.
  On a pull request, the two jobs wait for the approval of a reviewer of the environment `heavy-tests`.
  The author of the pull request can give it.
  A pull request that bumps the package of OpenShell gets it,
  because there the real gateway can refuse what oshbx sends.
- **The same files run on Docker and on Podman.**
  The job is a matrix over the two drivers, and no file of `integration/gateway/` names a driver.
  Its helper writes the plugin of the driver into `plugins=`, from `OPENSHELL_COMPUTE_DRIVER`.
  The job also starts the API of Podman for the user of the runner, which Docker doesn't need.
- **The sandbox images are checked by bats on Docker and on Podman.**
  `tests/image.sh` becomes `integration/image/sandbox-image.bats` and its helper,
  and every call goes through the driver.
  `Test (sandbox images)` runs `make test-image` as a matrix over the two drivers, on every pull request as it does now.
- **The gateway is `openshelld` from the package.**
  The job installs the Debian package of `ai-openshell/packages`, which brings the `openshell` command and `openshelld`,
  the gateway with the Docker and Podman drivers built in.
  It isn't `openshell-gateway`, which has no driver built in.
- **The package is pinned, and renovate keeps the pin.**
  The version is pinned in the workflow.
  Renovate follows the tags of the releases of `ai-openshell/packages` and moves the pin to each new one.
  Until upstream tags a release, the pin is the prerelease channel.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: integration tests of bats outside the suite that run oshbx against the real gateway
  and check the sandbox images with the driver.
  The change also adds a job of its own with the pin of the package that renovate moves.
  It scopes the mocks to the suite alone.
  The job of the images gets a leg per driver.
- `sandbox-image`: the scenario of an image of one architecture points at `make test-image` instead of `tests/image.sh`.

## Impact

- Files: `integration/` (new: `gateway/` and `image/`, each with a `test_helper.bash` and its files of bats).
  `tests/image.sh` is deleted, and `tests/sandbox-image.bats` has one test.
  Then `Makefile` (the targets `test-integration` and `test-image`), `.github/workflows/ci.yml`
  (the jobs `test-gateway` and `test-image`, and the environment of `test-macos`),
  `renovate.jsonc` (one custom manager), `openspec/specs/verification/spec.md`, `openspec/specs/sandbox-image/spec.md`.
- Order: apply after `oshbx-plugins-config-list`.
  The tests turn their plugins on with `plugins=`, the line that change adds.
  `oshbx-local-state` applies next and rewrites the cases of `integration/` on the volumes of a sandbox.
- Outside the repository, the environment `heavy-tests` has to exist, with its required reviewers.
- Outside the repository, each job needs a runner with Docker and Podman.
  `test-gateway` also needs the releases of `ai-openshell/packages`, and its gateway listens on `127.0.0.1:17670`.
- This change leaves out a real harness in a sandbox of the gateway: `integration/gateway/` runs stub harnesses.
  It also leaves out the VM driver, and a run on a schedule or on macOS.
