# Spec Delta

## ADDED Requirements

### Requirement: The packages build and install on a pull request

CI SHALL build the packages of every pull request.
It installs the `.deb` on the runner and the `.rpm` in a container of a distribution that uses rpm.
CI SHALL fail when a package does not install or when `oshbx --version` does not run from it.
A shell that does not complete `oshbx` from it fails the job too.
The packages of a pull request SHALL NOT be published.

#### Scenario: A package that does not install

- **WHEN** the `.deb` or the `.rpm` of a pull request does not install
- **THEN** the job fails

#### Scenario: Both packages install

- **WHEN** the `.deb` and the `.rpm` of a pull request install
- **THEN** `oshbx --version` exits with status 0 from each, each of bash, zsh and fish completes `oshbx` from each,
  and the job passes
