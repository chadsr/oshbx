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
the digests of their images with image-digests, the sandbox side as busybox ash with shellcheck,
the workflow with actionlint, the formatting with editorconfig-checker, biome, yamlfmt, taplo, pkl and rumdl,
the prose with vale, the typos with typos, the workflow's security with zizmor, and the `check-*` steps.

#### Scenario: A shell error

- **WHEN** a script has an error that shellcheck reports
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

Every external tool that a test makes oshbx call, the `openshell` command, Docker, `pass`, `openspec` and `mise`,
SHALL be a mock that stands first on PATH and logs its calls.
No test SHALL run a real one.

#### Scenario: The mocks come first

- **WHEN** a test starts
- **THEN** each mock is the first of its name on PATH, and it logs its calls

### Requirement: The tests leave the files of the developer alone

The tests SHALL point `HOME`, `XDG_CONFIG_HOME`, `XDG_STATE_HOME` and `TMPDIR` at folders of the test,
away from their defaults.

#### Scenario: A test writes state

- **WHEN** a test makes oshbx write its state
- **THEN** the state goes under the folders of the test and never under those of the developer

### Requirement: A test chooses what's on

The test helper SHALL offer a way to put a bundled agent, plugin or base into the configuration folder of a test.

#### Scenario: An agent in a test

- **WHEN** a test puts the agent `opencode` into its configuration folder
- **THEN** that agent alone is on for that test

### Requirement: Pinned development tools

A mise configuration with a lock file SHALL pin the development tools.

#### Scenario: A lock file

- **WHEN** `mise install` runs
- **THEN** it installs the pinned versions alone

### Requirement: The packages build and install on a pull request

CI SHALL build the packages of every pull request,
install the `.deb` on the runner and the `.rpm` in a container of a distribution that uses rpm,
and SHALL fail when a package does not install, when `oshbx --version` does not run from it,
or when a shell does not complete `oshbx` from it.
The packages of a pull request SHALL NOT be published.

#### Scenario: A package that does not install

- **WHEN** the `.deb` or the `.rpm` of a pull request does not install
- **THEN** the job fails

#### Scenario: Both packages install

- **WHEN** the `.deb` and the `.rpm` of a pull request install
- **THEN** `oshbx --version` exits with status 0 from each, each of bash, zsh and fish completes `oshbx` from each,
  and the job passes
