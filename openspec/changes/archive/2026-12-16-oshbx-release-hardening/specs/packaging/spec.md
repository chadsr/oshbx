# Spec Delta

## ADDED Requirements

### Requirement: The packages of one commit are the same from every build

A package SHALL depend on nothing of the machine or of the moment that built it.
Built twice from one commit, the `.deb` SHALL give the same bytes, and so shall the `.rpm`.

#### Scenario: A second build of one commit

- **WHEN** the workflow builds the packages of one commit a second time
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
Next to each package, next to the tarball and next to `SHA256SUMS`, it SHALL include `<file>.sigstore.json`.
That is a Sigstore bundle with the signature of that file, made under the identity of the release workflow.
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

## MODIFIED Requirements

### Requirement: A release is made from a tag

A release SHALL be made from an annotated tag of the form `vX.Y.Z` and from nothing else.
Its packages SHALL be built from the `git archive` of the tag,
so that `oshbx --version` reports the tag from an installed package,
as `command-interface` requires of a release archive.
It SHALL create the release as a draft and publish it as its last step.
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

- **WHEN** the workflow runs for a pull request
- **THEN** it builds the packages and publishes nothing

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
  as the folder to link the agents and plugins from

## RENAMED Requirements

- FROM: `### Requirement: The README documents the packages`
- TO: `### Requirement: The README documents the ways to install`

## REMOVED Requirements

### Requirement: A release has a checksum and an attestation per package

**Reason**: The attestation is looked up in the attestations of the repository and is no longer a file on the release.
A signature takes the place of its bundle.
**Migration**: Verify a signature with `cosign verify-blob --bundle` and an attestation with `gh attestation verify`,
as the README says.
