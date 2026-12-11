# verification Specification (Delta)

## Purpose

How the repository checks itself: one lint command, a test suite that never touches the real tools of the developer, and a run against a real gateway by hand.

## ADDED Requirements

### Requirement: One lint command

`hk check --all` SHALL run every lint and format step of the repository, and SHALL pass on a clean tree.

#### Scenario: A clean tree

- **WHEN** `hk check --all` runs on a clean tree
- **THEN** it passes

### Requirement: The lint steps

The lint SHALL cover the shell code with shellcheck, shfmt and shellharden, the Dockerfiles with hadolint, the workflow with actionlint, the formatting with editorconfig-checker, biome, yamlfmt, taplo, pkl and rumdl, the typos with typos, the workflow's security with zizmor, and the `check-*` steps.

#### Scenario: A shell error

- **WHEN** a script has an error that shellcheck reports
- **THEN** `hk check --all` fails

### Requirement: The policy files are linted

The lint SHALL pass each `bases/*/policy.yaml` to `openshell policy lint` as it is, and each `network.yaml` wrapped in `version: 1` and `network_policies:`. The lint needs no gateway.

#### Scenario: A fragment that is not valid

- **WHEN** a `network.yaml` holds what the lint refuses
- **THEN** `hk check --all` fails on it

### Requirement: The test suite

The test suite SHALL run with `bats --recursive --print-output-on-failure tests` and pass.

#### Scenario: It runs

- **WHEN** the command runs on a clean tree
- **THEN** every test passes

### Requirement: Every external tool is a mock

Every external tool that a test makes oshbx call, the OpenShell CLI, Docker, `pass`, `openspec` and `mise`, SHALL be a mock that stands first on PATH and logs its calls. No test SHALL run a real one.

#### Scenario: The mocks come first

- **WHEN** a test starts
- **THEN** each mock is the first of its name on PATH, and its calls are logged

### Requirement: The tests touch nothing of the developer

The tests SHALL point `HOME`, `XDG_CONFIG_HOME`, `XDG_STATE_HOME` and `TMPDIR` at folders of the test, away from their defaults.

#### Scenario: A test writes state

- **WHEN** a test makes oshbx write its state
- **THEN** it lands under the folders of the test, and nothing is written under those of the developer

### Requirement: A test chooses what is on

The test helper SHALL offer a way to put a bundled agent, plugin or base into the configuration folder of a test.

#### Scenario: An agent in a test

- **WHEN** a test asks for the agent `opencode`
- **THEN** that agent is on for that test, and nothing else is

### Requirement: Pinned development tools

The development tools SHALL be pinned in a mise configuration with a lock file.

#### Scenario: A lock file

- **WHEN** `mise install` runs
- **THEN** it installs exactly the pinned versions and nothing else

### Requirement: A run against a real gateway

The repository SHALL ship `tests/real.sh`, run by hand against a real gateway and Docker on a scratch repository in git's SHA-256 object format. It SHALL create the sandbox, push, play the agent, pull, and check that the work arrived. It SHALL remove what it made.

#### Scenario: It passes

- **WHEN** `tests/real.sh` runs on a set-up machine
- **THEN** it prints `real sandbox: ok`, and no sandbox, volume or state file of it remains

#### Scenario: A second agent joins

- **WHEN** `tests/real.sh` runs with two agents on
- **THEN** it starts a session of the second agent in the running sandbox, and that session sees the edit of the first
