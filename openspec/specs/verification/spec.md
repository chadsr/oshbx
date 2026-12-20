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
