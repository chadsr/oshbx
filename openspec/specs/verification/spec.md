# verification Specification

## Purpose

The repository checks itself with one lint command and a test suite.
The tests never run the real tools of the developer.

## Requirements

### Requirement: One lint command

`hk check --all` SHALL run every lint and format step of the repository, and SHALL pass on a clean tree.

#### Scenario: A clean tree

- **WHEN** `hk check --all` runs on a clean tree
- **THEN** it passes

### Requirement: The lint steps

The lint SHALL cover the shell code with shellcheck, shfmt and shellharden, the Dockerfiles with hadolint,
the sandbox side as busybox ash with shellcheck, the POSIX side with `sh -n`,
the options that macOS lacks with the `macos-gnu-flags` rule of arbitre, the workflow with actionlint,
the formatting with editorconfig-checker, biome, yamlfmt, taplo, pkl and rumdl, the prose with vale,
the typos with typos, the workflow's security with zizmor, the `check-*` steps and a build of the docs.

#### Scenario: A shell error

- **WHEN** a script has an error that shellcheck reports
- **THEN** `hk check --all` fails

#### Scenario: A page that has no file

- **WHEN** the sidebar of the docs lists a page whose file doesn't exist
- **THEN** `hk check --all` fails

### Requirement: Linting of the policy files

The lint SHALL pass each `bases/*/policy.yaml` to `openshell policy lint` as it's,
and each `network.yaml` wrapped in `version: 1` and `network_policies:`.
The lint works without a gateway.

#### Scenario: A fragment that is not valid

- **WHEN** a `network.yaml` holds what the lint refuses
- **THEN** `hk check --all` fails on it

### Requirement: The test suite

The test suite SHALL run with `bats --recursive --print-output-on-failure tests` and pass.

#### Scenario: It runs

- **WHEN** the command runs on a clean tree
- **THEN** every test passes

### Requirement: Every external tool is a mock

Every external tool that a test of the suite makes oshbx call, the `openshell` command, Docker, `pass`,
`openspec` and `mise`, SHALL be a mock that stands first on PATH and logs its calls.
No test of the suite SHALL run a real one.

#### Scenario: The mocks come first

- **WHEN** a test starts
- **THEN** each mock is the first of its name on PATH, and it logs its calls

### Requirement: The tests leave the files of the developer alone

The tests SHALL point `HOME`, `XDG_CONFIG_HOME`, `XDG_STATE_HOME` and `TMPDIR` at folders of the test,
away from their defaults.

#### Scenario: A test writes state

- **WHEN** a test makes oshbx write its state
- **THEN** the state goes under the folders of the test and never under those of the developer

### Requirement: Pinned development tools

A mise configuration with a lock file SHALL pin the development tools.

#### Scenario: A lock file

- **WHEN** `mise install` runs
- **THEN** it installs the pinned versions alone

### Requirement: The packages install before anything is published

Before the release workflow signs or publishes anything,
it SHALL install the `.deb` on the runner and the `.rpm` in a container of a distribution that uses rpm.
It SHALL fail when a package doesn't install or when `oshbx --version` doesn't run from it.

#### Scenario: A package that does not install

- **WHEN** the `.deb` or the `.rpm` doesn't install
- **THEN** the workflow fails and publishes nothing

#### Scenario: Both packages install

- **WHEN** the `.deb` and the `.rpm` install
- **THEN** `oshbx --version` exits with status 0 from each, and the workflow goes on

### Requirement: A test chooses the plugins that are on

The test helper SHALL offer a way to put a bundled plugin or base into the configuration folder of a test.

#### Scenario: A harness in a test

- **WHEN** a test puts the harness `opencode` into its configuration folder
- **THEN** that plugin alone is on for that test

### Requirement: A run against the real gateway

The repository SHALL hold `integration/gateway/` outside `tests/`, with one file of bats per area,
that runs oshbx against the real `openshelld` gateway on a scratch repository, on Docker and on Podman.
The files and their assertions SHALL be the same on each driver.
Each file SHALL fail before its first test without a registered gateway or without the driver it runs on.
Each test SHALL have a scratch folder, a provider and a sandbox of its own, depend on no other test,
and remove what it made.

#### Scenario: It passes

- **WHEN** the files run on a machine where `openshelld` is registered and the driver runs
- **THEN** they set up a provider that has no credential, and they go through `rebuild`, `push`, `pull`,
  two sessions in one sandbox and `discard`, and every test passes

#### Scenario: In parallel

- **WHEN** the files run with `--jobs`
- **THEN** the tests run in parallel, across the files and within a file, and each passes as it does alone

#### Scenario: The same files on each driver

- **WHEN** the files run with `OPENSHELL_COMPUTE_DRIVER=podman`
- **THEN** they are the files that run with Docker, with the same assertions,
  and `plugins=` in their configuration turns on the plugin `podman`

#### Scenario: It removes what it made

- **WHEN** a test ends, by success or by failure
- **THEN** `openshell sandbox list` has no sandbox of the test, the `volume ls` of the driver has no volume of it,
  its scratch folder is gone, and `openshell provider get` fails for the provider of the test

#### Scenario: Not in the suite

- **WHEN** `bats --recursive --print-output-on-failure tests` runs
- **THEN** no file of `integration/` runs, and no real tool does

#### Scenario: Without a gateway

- **WHEN** the files run where no gateway is registered or the driver doesn't run
- **THEN** each fails before its first test, and it doesn't skip a test

### Requirement: A run of the sandbox images on each driver

The repository SHALL hold `integration/image/`,
with files of bats that build the sandbox images with the driver and check them.
`make test-image` SHALL run them.
The files and their assertions SHALL be the same on Docker and on Podman.
They SHALL fail without the driver, and SHALL remove the images and the containers they made.

#### Scenario: It passes

- **WHEN** the files run on a machine where the driver runs
- **THEN** every layer builds and every test passes

#### Scenario: The same files on each driver

- **WHEN** the files run with `OPENSHELL_COMPUTE_DRIVER=podman`
- **THEN** they are the files that run with Docker, with the same assertions

#### Scenario: Without the driver

- **WHEN** the files run where the driver doesn't run
- **THEN** each fails before its first test, and it doesn't skip a test

#### Scenario: It removes what it made

- **WHEN** a file ends, by success or by failure
- **THEN** the driver has no image and no container of the file

### Requirement: A job for the real gateway

CI SHALL run the integration tests in a job of its own, once per driver: Docker and Podman.
The job SHALL run on a push to `main` and by `workflow_dispatch`.
On a pull request SHALL it wait for the approval of a reviewer of the environment `heavy-tests` before it runs,
as the job for macOS does, and it SHALL not wait for that job.

#### Scenario: A push to `main`

- **WHEN** a commit is pushed to `main`
- **THEN** the job runs on each driver

#### Scenario: By hand

- **WHEN** the workflow starts by `workflow_dispatch`
- **THEN** the job runs on the branch that was chosen

#### Scenario: A pull request

- **WHEN** a pull request opens or gets a commit
- **THEN** the job waits for the approval of a reviewer of `heavy-tests`, and runs on each driver once it's given

#### Scenario: Without an approval

- **WHEN** nobody approves the environment
- **THEN** the job doesn't run, and the other jobs run as before

### Requirement: A job for the sandbox images on each driver

CI SHALL build and check the sandbox images in a job of its own, once per driver: Docker and Podman.
The job SHALL run on every pull request.

#### Scenario: A pull request

- **WHEN** a pull request opens or gets a commit
- **THEN** the job runs on each driver

#### Scenario: A push to main

- **WHEN** a commit is pushed to `main`
- **THEN** the job runs on each driver

### Requirement: The package of the job is pinned

The job SHALL install the Debian package of OpenShell of `ai-openshell/packages` at the version pinned in the workflow.
That package installs `openshelld` with the Docker and Podman drivers built in.
Renovate SHALL move the pin to each new tag of the releases of that repository.

#### Scenario: The pin

- **WHEN** the job starts
- **THEN** `openshell` and `openshelld` on the runner are the ones of the pinned package,
  and no `openshell-gateway` is installed

#### Scenario: A new release

- **WHEN** `ai-openshell/packages` publishes a release with a new tag
- **THEN** renovate opens a pull request that moves the pin to it, and the job runs there once a reviewer approves it

#### Scenario: The prerelease channel

- **WHEN** the pin is `pre`, as long as that repository has no tagged release
- **THEN** the job installs the latest prerelease, and renovate proposes nothing for the pin
