# Spec Delta

## Purpose

What a package of oshbx holds and where it installs it, where its completion scripts go and what the package depends on.
Then what a release publishes, and how a user verifies a release.

## ADDED Requirements

### Requirement: A package contains the tree of a tag

A package of oshbx SHALL hold what `git archive` holds of its tag: the entry point, `lib/`, `agents/`, `plugins/`,
`bases/`, `docs/`, `examples/`, `completions/`, `README.md` and `LICENSE`, and nothing a checkout has beside those.
The `.deb` and the `.rpm` SHALL install the same files and links.
The one file beside the tree SHALL be `LICENSE` once more at `/usr/share/licenses/oshbx/LICENSE`,
which the rpm marks as a license file.

#### Scenario: The file list of the deb

- **WHEN** the file list of the `.deb` is read
- **THEN** it lists every file of the `git archive` of the tag, and no file of `tests/`, `.github/` or `packaging/`

#### Scenario: The file list of the rpm

- **WHEN** the file lists of the `.deb` and of the `.rpm` are compared
- **THEN** they name the same files and links

#### Scenario: The license file

- **WHEN** a package is installed
- **THEN** `/usr/share/licenses/oshbx/LICENSE` holds the license, and the rpm lists it as a license file

#### Scenario: The executable files

- **WHEN** the modes of the files of an installed package are read
- **THEN** every file a checkout has as executable is executable, and no other one is

### Requirement: The install location of a package

A package SHALL install the tree under `/usr/share/oshbx/`, since none of its files depends on an architecture,
and `/usr/bin/oshbx` SHALL be a link to `/usr/share/oshbx/oshbx`. oshbx SHALL find its libraries, agents,
plugins and bases there as a checkout has them.

#### Scenario: The link on the PATH

- **WHEN** `readlink -f /usr/bin/oshbx` runs after the package is installed
- **THEN** it prints `/usr/share/oshbx/oshbx`

#### Scenario: Run from a package

- **WHEN** `oshbx --version` runs from an installed package
- **THEN** it prints `oshbx <tag>` and exits with status 0, so its libraries were found

### Requirement: The completion scripts are installed for the shells

A package SHALL link the three completion scripts into the directories that bash-completion,
zsh and fish search by default.
These are `/usr/share/bash-completion/completions/oshbx`,
`/usr/share/zsh/site-functions/_oshbx` and `/usr/share/fish/vendor_completions.d/oshbx.fish`.
The links are `completions/oshbx.bash`, `completions/_oshbx` and `completions/oshbx.fish`.
Each shell looks there by default, on every distribution of these packages.

#### Scenario: The links for the shells

- **WHEN** the package is installed
- **THEN** each of the three paths leads to its file under `/usr/share/oshbx/completions/`

#### Scenario: A shell completes from a package

- **WHEN** bash, zsh or fish completes the first word after `oshbx` on a system with the package installed
- **THEN** it offers every command of `command-interface`, and nothing was sourced or linked by hand

### Requirement: The version of a package

The packages of tag `vX.Y.Z` SHALL be `oshbx_X.Y.Z-1_all.deb` and `oshbx-X.Y.Z-1.noarch.rpm`,
with the version of the tag without its `v` and release 1.
Both are architecture-independent, since no file of the tree depends on one.

#### Scenario: The names of the packages

- **WHEN** tag `vX.Y.Z` is released
- **THEN** the release holds `oshbx_X.Y.Z-1_all.deb` and `oshbx-X.Y.Z-1.noarch.rpm`

#### Scenario: The architecture of the packages

- **WHEN** the metadata of the packages is read
- **THEN** the deb says `Architecture: all` and the rpm `BuildArch: noarch`

### Requirement: The dependencies of a package

A package SHALL depend on bash 4.4 or newer, git 2.38 or newer and `jq`, and on nothing else.
The other tools that the README lists come with every Linux distribution.
It SHALL name the OpenShell CLI as a suggestion and not as a dependency, since no distribution packages it.
The package SHALL NOT depend on Docker or Podman, which the `docker` and `podman` plugins alone need.

#### Scenario: The deb without the OpenShell CLI

- **WHEN** the `.deb` is installed on a system that has neither the OpenShell CLI, Docker nor Podman
- **THEN** the installation succeeds

#### Scenario: The rpm without the OpenShell CLI

- **WHEN** the `.rpm` is installed on a system that has neither the OpenShell CLI, Docker nor Podman
- **THEN** the installation succeeds

#### Scenario: The dependency fields

- **WHEN** the dependency fields of the packages are read
- **THEN** they require bash, git and `jq` with those versions and list `openshell` as suggested.
  They mention neither Docker nor Podman

### Requirement: A release is made from a tag

A release SHALL be made from a tag of the form `vX.Y.Z` and from nothing else.
Its packages SHALL be built from the `git archive` of the tag,
so that `oshbx --version` reports the tag from an installed package,
as `command-interface` requires of a release archive.

#### Scenario: A tag of the right form

- **WHEN** a tag `vX.Y.Z` is pushed
- **THEN** the workflow builds the packages from the tag and publishes them to the release of the tag

#### Scenario: A tag of another form

- **WHEN** a tag that is not of that form is pushed
- **THEN** no release is published

#### Scenario: The version from a package

- **WHEN** `oshbx --version` runs from an installed package of tag `vX.Y.Z`
- **THEN** it prints `oshbx vX.Y.Z`

#### Scenario: A pull request

- **WHEN** the workflow runs for a pull request
- **THEN** it builds the packages and publishes nothing

### Requirement: A release has a checksum and an attestation per package

A release SHALL include `SHA256SUMS`, the SHA-256 of every file of the release.
Next to each package comes `<package>.sigstore.json`: a Sigstore bundle with the SLSA provenance of that package,
signed in the job that built it.
The bundle gives the digest of its subject.

#### Scenario: The checksums

- **WHEN** `sha256sum -c SHA256SUMS` runs in a folder with the files of the release
- **THEN** every file is reported as OK

#### Scenario: An attestation looked up

- **WHEN** a package of the release is verified against the attestations of the repository
- **THEN** one is found for its digest, made by the workflow that released its tag

#### Scenario: An attestation read from the release

- **WHEN** `<package>.sigstore.json` is verified against `<package>` with the identity of the release workflow
- **THEN** the verification passes

### Requirement: The README documents the packages

The README SHALL tell how to install the packages with `apt` and with `dnf`, and how to remove them.
It SHALL tell how to verify a release, and that bash,
zsh and fish complete `oshbx` from a package with nothing sourced or linked.
For a package, it SHALL give `/usr/share/oshbx` as the place the agents and plugins are linked from.

#### Scenario: The installation from a package

- **WHEN** the installation steps of the README are read
- **THEN** they list both packages, with a command that installs each and one that removes each.
  They tell how to verify a release and give `/usr/share/oshbx` as the place the agents and plugins link from.
  They also say that the shells complete `oshbx` from a package on their own
