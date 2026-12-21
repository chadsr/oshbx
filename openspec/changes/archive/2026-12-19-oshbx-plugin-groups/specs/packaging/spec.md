# Spec Delta

## MODIFIED Requirements

### Requirement: A package contains the tree of a tag

A package of oshbx SHALL hold what `git archive` holds of its tag: the entry point, `lib/`, `plugins/`, `bases/`,
`docs/`, `completions/`, `README.md` and `LICENSE`, and nothing a checkout has beside those.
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
and `/usr/bin/oshbx` SHALL be a link to `/usr/share/oshbx/oshbx`. oshbx SHALL find its libraries,
plugins and bases there as a checkout has them.

#### Scenario: The link on the PATH

- **WHEN** `readlink -f /usr/bin/oshbx` runs after the package is installed
- **THEN** it prints `/usr/share/oshbx/oshbx`

#### Scenario: Run from a package

- **WHEN** `oshbx --version` runs from an installed package
- **THEN** it prints `oshbx <tag>` and exits with status 0, so its libraries were found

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
  as the folder of the bundled plugins, and says to turn them on with `oshbx plugins enable`
