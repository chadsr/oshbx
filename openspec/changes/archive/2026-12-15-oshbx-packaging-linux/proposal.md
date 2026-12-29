# Proposal

## Why

oshbx installs today by cloning the repository and linking the script onto `PATH`.
That asks every user to keep a git checkout and to update it by hand.
A `.deb` and an `.rpm` are built by CI from a tag.
Each is published as a release artifact with a checksum and a signed attestation.
The package manager can then install, upgrade and remove oshbx.
A user can check that what they installed is what the workflow built.

## What Changes

- **A tag `vX.Y.Z` is a release.**
  Pushing one builds `oshbx_X.Y.Z-1_all.deb` and `oshbx-X.Y.Z-1.noarch.rpm` from the `git archive` of the tag.
  That way `oshbx --version` reports the tag from an installed package.
  The workflow publishes both to a GitHub Release of the tag with `SHA256SUMS`.
  For each, it adds a Sigstore provenance attestation `<file>.sigstore.json`,
  made by `actions/attest` in the job that built them.
- **The packages install the tree of a checkout**, under `/usr/share/oshbx`,
  with `/usr/bin/oshbx` a link to `oshbx` in it.
  The bundled agents, plugins and bases, the libraries and the docs are found where a checkout has them.
- **The completion scripts go where the shells read them.**
  Each package links the scripts of bash, zsh and fish into the directories the shells search by default.
  A new shell then completes the commands of `oshbx` with nothing sourced or linked by hand.
- **The packages depend on bash 4.4 or newer, git 2.38 or newer and `jq`, and name `openshell` as a suggestion alone.**
  No distribution packages the OpenShell CLI, and a hard dependency would make oshbx impossible to install.
- **Every pull request builds and installs the packages**: the deb on the runner and the rpm in a Fedora container.
  It checks what `oshbx --version` prints, where `/usr/bin/oshbx` leads, and that bash, zsh and fish complete `oshbx`,
  so packaging cannot break between releases.
- **The README** documents installing, verifying and removing the packages,
  and says that the shells complete `oshbx` from a package on their own.

The existing commands don't change, and nothing is **BREAKING**.

## Capabilities

### New Capabilities

- `packaging`: the contents and the install locations of a package, with its completion links and its dependencies.
  It also covers what a release publishes, and how a user verifies a release.

### Modified Capabilities

- `verification`: a pull request builds the packages and installs them.

## Impact

Code: a new `packaging/` (the nFPM configuration and the build script),
`.github/workflows/release.yml` and a `package` job in `.github/workflows/ci.yml`.
The images of nFPM and of Fedora run as steps of both workflows.
`/packaging` is export-ignored in `.gitattributes`.
`oshbx`, `lib/oshbx/` and `completions/` do not change.

Docs: `README.md`.
Specs: `packaging`, `verification`.
