# verification Specification (Delta)

## Purpose

The repository checks itself with one lint command and a test suite that never runs the real tools of the developer.
A run against a real gateway by hand comes on top.

## ADDED Requirements

### Requirement: One lint command

`hk check --all` SHALL run every lint and format step of the repository, and SHALL pass on a clean tree.

#### Scenario: A clean tree

- **WHEN** `hk check --all` runs on a clean tree
- **THEN** it passes

### Requirement: The lint steps

The lint SHALL cover the shell code with shellcheck, shfmt and shellharden, and the Dockerfiles with hadolint.
It SHALL cover the workflow with actionlint and the formatting with editorconfig-checker, biome, yamlfmt, taplo,
pkl and rumdl.
It also covers the typos with typos and the workflow's security with zizmor.
The `check-*` steps are covered too.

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

### Requirement: A run against a real gateway

The repository SHALL bundle `tests/real.sh`,
run by hand against a real gateway and Docker on a scratch repository in git's SHA-256 object format.
It SHALL create the sandbox, push, play the agent, pull, and check that the work arrived.
It SHALL remove what it made.

#### Scenario: It passes

- **WHEN** `tests/real.sh` runs on a set-up machine
- **THEN** it prints `real sandbox: ok`, and no sandbox, volume, or state file of it remains

#### Scenario: A second agent joins

- **WHEN** `tests/real.sh` runs with two agents on
- **THEN** it starts a session of the second agent in the running sandbox, and that session sees the edit of the first
