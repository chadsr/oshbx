# packaging Specification

## Purpose

What a package of oshbx holds and where it installs it, where its completion scripts go, what the package depends on,
what a release publishes, and how a user verifies a release.

## Requirements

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

A package SHALL link `completions/oshbx.bash` to `/usr/share/bash-completion/completions/oshbx`,
`completions/_oshbx` to `/usr/share/zsh/site-functions/_oshbx`
and `completions/oshbx.fish` to `/usr/share/fish/vendor_completions.d/oshbx.fish`, the directories that bash-completion,
zsh and fish search by default on every distribution of these packages.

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

A package SHALL depend on bash 4.4 or newer, git 2.38 or newer and `jq`, and on nothing else,
since the other tools the README names come with every Linux distribution.
It SHALL name the OpenShell CLI as a suggestion and not as a dependency, since no distribution packages it,
and SHALL NOT depend on Docker or Podman, which the `docker` and `podman` plugins alone need.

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

A release SHALL be made from an annotated tag of the form `vX.Y.Z` and from nothing else.
Its packages SHALL be built from the `git archive` of the tag,
so that `oshbx --version` reports the tag from an installed package,
as `command-interface` requires of a release archive.
It SHALL publish the release as its last step.
It SHALL leave a published release as it is.

#### Scenario: A tag of the right form

- **WHEN** an annotated tag `vX.Y.Z` is pushed
- **THEN** the workflow publishes the packages and the tarball of the tag to the release of the tag

#### Scenario: A lightweight tag

- **WHEN** a lightweight tag `vX.Y.Z` is pushed
- **THEN** the workflow stops at its first step with a message that says the tag must be annotated,
  and publishes nothing

#### Scenario: A tag of another form

- **WHEN** a tag that is not of that form is pushed
- **THEN** no release is published

#### Scenario: The version from a package

- **WHEN** `oshbx --version` runs from an installed package of tag `vX.Y.Z`
- **THEN** it prints `oshbx vX.Y.Z`

#### Scenario: A pull request

- **WHEN** a pull request is opened or updated
- **THEN** the release workflow does not run, and nothing is built or published

#### Scenario: A re-run of a published release

- **WHEN** the workflow runs again for a tag whose release is published
- **THEN** it stops at the step that creates the release, and the release keeps its files

### Requirement: The README documents the ways to install

The README SHALL have a subheading for each way to install.
Debian and Ubuntu get one with `apt`, and Fedora one with `dnf`.
A third subheading is for the tarball, on the other systems.
Each SHALL verify its file with `gh attestation verify` and say how to install and remove it.
One block before them SHALL download every file and run `sha256sum -c` and `cosign verify-blob`.
The step after them SHALL give the folder of the tree, and say that a package completes `oshbx` in bash, zsh and fish.

#### Scenario: The installation from a package

- **WHEN** the subheadings for Debian and Ubuntu and for Fedora are read
- **THEN** they list both packages, with a command that installs each and one that removes each.
  Each verifies its package by `gh attestation verify` first

#### Scenario: The installation from the tarball

- **WHEN** the subheading for the other systems is read
- **THEN** it verifies `oshbx_X.Y.Z.tar.gz` by `gh attestation verify`, and tells how to extract and to remove it

#### Scenario: The verification of a release

- **WHEN** the block before the subheadings is read
- **THEN** it downloads every file of the release, so that `sha256sum -c` finds all that `SHA256SUMS` lists,
  and it verifies the signature of `SHA256SUMS` with `cosign verify-blob`

#### Scenario: The folder of the tree

- **WHEN** the step after the subheadings is read
- **THEN** it gives `/usr/share/oshbx` for a package and `~/.local/share/oshbx` for a tarball,
  as the folder of the bundled profiles, and says to turn the bundled agents and plugins on with `oshbx plugins enable`

### Requirement: The packages of one commit are the same from every build

A package SHALL depend on nothing of the machine or of the moment that built it.
Built twice from one commit, the `.deb` SHALL give the same bytes, and so shall the `.rpm`.

#### Scenario: A second build of one commit

- **WHEN** the packages of one commit are built a second time
- **THEN** the two `.deb` files have the same SHA-256, and so do the two `.rpm` files

### Requirement: The release has a tarball of the tag

A release SHALL include `oshbx-X.Y.Z.tar.gz`, what `git archive` makes of the tag,
with the folder `oshbx-X.Y.Z/` at its top and nothing of an architecture in its name.
Like a package, it SHALL be signed and listed in `SHA256SUMS`.

#### Scenario: The tarball of a release

- **WHEN** an annotated tag `vX.Y.Z` is released
- **THEN** the release holds `oshbx-X.Y.Z.tar.gz`, whose first entry is the folder `oshbx-X.Y.Z/`

#### Scenario: The tarball and the packages

- **WHEN** the file list of the tarball is compared with the files the `.deb` installs under `/usr/share/oshbx/`
- **THEN** they name the same files

#### Scenario: The version from a tarball

- **WHEN** `oshbx --version` runs from an extracted tarball of tag `vX.Y.Z`
- **THEN** it prints `oshbx vX.Y.Z`

### Requirement: A release has a checksum, a signature per file and one attestation

A release SHALL include `SHA256SUMS`, the SHA-256 of the packages,
of the tarball and of each `<file>.sigstore.json` but its own.
Next to each package, next to the tarball and next to `SHA256SUMS`, it SHALL include `<file>.sigstore.json`,
a Sigstore bundle with the signature of that file, made under the identity of the release workflow.
It SHALL include one attestation with the SLSA build provenance of each file listed in `SHA256SUMS`,
signed in the job that built those files.

#### Scenario: The checksums

- **WHEN** `sha256sum -c SHA256SUMS` runs in a folder with the files of the release
- **THEN** every file is reported as OK

#### Scenario: A signature read from the release

- **WHEN** the signature of a package or of the tarball is verified against its file with `cosign verify-blob`
  and the identity of the release workflow
- **THEN** the verification passes

#### Scenario: The signature of the checksums

- **WHEN** `SHA256SUMS.sigstore.json` is verified against `SHA256SUMS` with `cosign verify-blob`
  and the identity of the release workflow
- **THEN** the verification passes

#### Scenario: An attestation looked up

- **WHEN** a file listed in `SHA256SUMS` is verified against the attestations of the repository
- **THEN** one is found for its digest, made by the workflow that released its tag
