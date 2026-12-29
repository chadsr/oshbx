# Proposal

## Why

A review of the release workflow against ten projects that publish Linux packages or Sigstore attestations found
where it departs from their practice.
A re-run overwrites a published release, the packages differ from one build to the next.
The workflow doesn't prove that a user can verify what it published.
The `.sigstore.json` files are copies of an attestation.
Each of the ten projects leaves them out.
A check of one without the API of GitHub isn't documented either.

## What Changes

- **A package is the same bytes from every build of one commit.**
  The packages take their dates from the commit instead of the clock of the runner,
  and the build host written into the rpm is fixed.
  The `package` job builds each package twice and compares the two files.
- **Each package, the tarball and `SHA256SUMS` are signed with cosign.**
  `<file>.sigstore.json` is the file of that signature,
  which `cosign verify-blob` checks against the file and the release workflow.
  One attestation over `SHA256SUMS` is the provenance of each file it lists.
- **The release has a tarball of the tag.**
  `oshbx-X.Y.Z.tar.gz` is what `git archive` makes of the tag, with the folder `oshbx-X.Y.Z/` at its top.
  It is for the systems without a package, and its name is the same on every system and every architecture.
- **A release is a draft until its files are uploaded.**
  `gh release create` creates it as a draft, uploads to it and publishes it in one command.
  A run on a published release stops there and leaves the release as it is.
- **The README** has a subheading for each way to install,
  and tells how to verify a signature without the API of GitHub.

Nothing is **BREAKING**: no release exists yet.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `packaging`: "A release is made from a tag" requires an annotated tag and the draft.
  One new requirement makes the packages the same from every build,
  and another puts a tarball of the tag on the release.
  In place of "A release has a checksum and an attestation per package" comes a new requirement.
  It asks for a checksum, a signature per file and one attestation.
  The requirement "The README documents the packages" becomes "The README documents the ways to install" instead.

## Impact

Code: `.github/workflows/release.yml`, the `package` job of `.github/workflows/ci.yml`,
`packaging/stage.sh` and `packaging/nfpm.yaml`.
A third-party action joins the two the repository has, `sigstore/cosign-installer`, pinned by commit like them.

Docs: `README.md`.

Specs: `packaging`.
