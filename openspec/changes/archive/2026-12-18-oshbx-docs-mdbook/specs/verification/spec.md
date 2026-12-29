# Spec Delta

## MODIFIED Requirements

### Requirement: The lint steps

The lint SHALL cover the shell code with shellcheck, shfmt and shellharden.
It SHALL cover the Dockerfiles with hadolint, and the sandbox side as busybox ash with shellcheck.
The POSIX side gets `sh -n`. arbitre checks the options
that macOS lacks with its `macos-gnu-flags` rule. actionlint takes the workflow, and zizmor its security.
The formatting gets editorconfig-checker, biome, yamlfmt, taplo, pkl and rumdl. vale checks the prose,
and typos the typos.
The `check-*` steps and a build of the docs are covered too.

#### Scenario: A shell error

- **WHEN** a script has an error that shellcheck reports
- **THEN** `hk check --all` fails

#### Scenario: A page that has no file

- **WHEN** the sidebar of the docs lists a page whose file doesn't exist
- **THEN** `hk check --all` fails
