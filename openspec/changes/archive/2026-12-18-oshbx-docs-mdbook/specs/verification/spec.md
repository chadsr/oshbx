# Spec Delta

## MODIFIED Requirements

### Requirement: The lint steps

The lint SHALL cover the shell code with shellcheck, shfmt and shellharden, the Dockerfiles with hadolint,
the sandbox side as busybox ash with shellcheck, the POSIX side with `sh -n`,
the options that macOS lacks with the `macos-gnu-flags` rule of jactionlint, the workflow with actionlint,
the formatting with editorconfig-checker, biome, yamlfmt, taplo, pkl and rumdl, the prose with vale,
the typos with typos, the workflow's security with zizmor, the `check-*` steps and a build of the docs.

#### Scenario: A shell error

- **WHEN** a script has an error that shellcheck reports
- **THEN** `hk check --all` fails

#### Scenario: A page that has no file

- **WHEN** the sidebar of the docs lists a page whose file doesn't exist
- **THEN** `hk check --all` fails
