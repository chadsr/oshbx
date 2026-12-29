# Spec Delta

## MODIFIED Requirements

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
  as the folder of the bundled profiles.
  It also says to turn the bundled agents and plugins on with `oshbx plugins enable`.
