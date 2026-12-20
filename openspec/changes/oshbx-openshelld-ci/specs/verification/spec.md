# Spec Delta

## ADDED Requirements

### Requirement: A run against the real gateway

The repository SHALL hold `integration/gateway/` outside `tests/`, with one file of bats per area,
that runs oshbx against the real `openshelld` gateway on a scratch repository, on Docker and on Podman.
The files and their assertions SHALL be the same on each driver.
Each file SHALL fail without a registered gateway or without the driver it runs on, and SHALL remove what it made.

#### Scenario: It passes

- **WHEN** the files run on a machine where `openshelld` is registered and the driver runs
- **THEN** they set up a provider that has no credential, and they go through `rebuild`, `push`, `pull`,
  two sessions in one sandbox and `discard`, and every test passes

#### Scenario: The same files on each driver

- **WHEN** the files run with `OPENSHELL_COMPUTE_DRIVER=podman`
- **THEN** they are the files that run with Docker, with the same assertions,
  and `plugins=` in their configuration turns on the plugin `podman`

#### Scenario: It removes what it made

- **WHEN** a file ends, by success or by failure
- **THEN** `openshell sandbox list` has no sandbox of the file, the `volume ls` of the driver has no volume of it,
  its scratch folder is gone, and `openshell provider get` fails for the provider of the file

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
The job SHALL run on a push to `main`, by `workflow_dispatch`, and on a pull request with the label `openshell-package`.
On no other pull request SHALL it run, and it SHALL not wait for the job of macOS.

#### Scenario: A push to `main`

- **WHEN** a commit is pushed to `main`
- **THEN** the job runs on each driver

#### Scenario: By hand

- **WHEN** the workflow starts by `workflow_dispatch`
- **THEN** the job runs on the branch that was chosen

#### Scenario: A pull request with the label

- **WHEN** a pull request has the label `openshell-package`,
  which renovate puts on the pull requests that bump the package of OpenShell
- **THEN** the job runs, although the job of macOS is skipped

#### Scenario: Any other pull request

- **WHEN** a pull request without the label opens or gets a commit
- **THEN** the job is skipped, and the other jobs run as before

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
- **THEN** renovate opens a pull request that moves the pin to it,
  and that pull request has the label `openshell-package`

#### Scenario: The prerelease channel

- **WHEN** the pin is `pre`, as long as that repository has no tagged release
- **THEN** the job installs the latest prerelease, and renovate proposes nothing for the pin

## MODIFIED Requirements

### Requirement: Every external tool is a mock

Every external tool that a test of the suite makes oshbx call, the `openshell` command, Docker, `pass`,
`openspec` and `mise`, SHALL be a mock that stands first on PATH and logs its calls.
No test of the suite SHALL run a real one.

#### Scenario: The mocks come first

- **WHEN** a test starts
- **THEN** each mock is the first of its name on PATH, and it logs its calls
