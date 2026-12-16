# Design

## Context

See proposal.md for why the release workflow changes.
The change replaces decisions 6 and 7 of `oshbx-packaging-linux`, on the re-run and on the attestation,
and leaves its other decisions as they are.
It builds on:

- **nFPM takes the build date from the environment.**
  It reads `SOURCE_DATE_EPOCH` for the date of the files it packs,
  and takes the current time where the variable is absent.
  It writes the name of the build machine into the rpm unless the configuration gives one.
- **`git archive` writes the time of the commit into the date of each file.**
  The commit time is the one date a tag has, whichever runner builds it.
- **The workflows of CI and of the release build the packages.**
  The `package` job and the release workflow run the same nFPM steps, so a change to one must be made in the other.
- **`actions/attest` takes a checksums file as its subjects.**
  One step then attests the files that the checksums file lists.
- **Keyless signing with cosign reads the token of the job from the environment of a step.**
  Whether a step that runs a container receives those variables is not established.

The requirements are in `specs/`, and this document doesn't restate them.

## Goals / Non-Goals

**Goals:**

- A user can verify a release without the API of GitHub.
- A user on a system without a package installs from a file the workflow signed.
- A re-run cannot change what a user installed from a published release.

**Non-Goals:**

- An approval before the release job runs.
- An apt or `dnf` repository.
- A zip archive.
- A signature made with a key of the maintainer: the signature comes from the certificate of the workflow.

## Decisions

### 1. The commit time is the build date, and the rpm gets a fixed build host

`packaging/build.sh stage` writes the time of the commit to `GITHUB_OUTPUT` next to the version.
Both workflows pass it to each nFPM step as `SOURCE_DATE_EPOCH`.
`packaging/nfpm.yaml` sets `buildhost` of the rpm to `localhost`,
since the name of a hosted runner changes with every run.
The `package` job builds each package a second time into another folder and compares the two files.
A build that starts to depend on its runner then fails on a pull request.
*Alternative: the date in the configuration of nFPM.*
A date written by hand at every release.
*Alternative: no comparison in CI.*
The first release would show a difference, after the packages were made.

### 2. cosign signs each package, the tarball and the checksums, in a step on the runner

`sigstore/cosign-installer`, pinned by commit, installs a release of cosign whose SHA it checks.
`cosign sign-blob --bundle` writes `<file>.sigstore.json`, a Sigstore bundle,
under the certificate of the release workflow.
`cosign verify-blob --bundle` checks it against the file and the identity of that workflow,
with no API of GitHub in between. sigstore/cosign,
aquasecurity/trivy and open-telemetry/opentelemetry-collector-releases publish bundles of this kind with their releases.
This replaces decision 7 of `oshbx-packaging-linux`, which copied the bundle of `actions/attest` to the release.
*Alternative: running the image of cosign as a container step, the way nFPM runs.*
The certificate is requested with the token of the job,
and whether a container step receives that token is not established.
A step on the runner has it for sure.
*Alternative: the attestation as the only proof, as cli/cli publishes.*
Such a release verifies through the API of GitHub alone.

### 3. One attestation for the packages, the tarball and their signatures

One step of `actions/attest` takes `SHA256SUMS` as its subjects, after the file is written.
Its subjects are the two packages, the tarball and their signatures,
and `gh attestation verify` finds it for each of them. aquasecurity/trivy
and goreleaser/goreleaser attest through their checksums file, which the README of the action recommends.
*Alternative: one attestation per package, as before.*
The same lookup for each package, for one step more.

### 4. A user verifies a release with the commands of the README

The commands of the README, `sha256sum -c`, `cosign verify-blob` and `gh attestation verify`, are what a user runs.
They run by hand against the first release,
and the identity they name changes only when the workflow moves. goreleaser/goreleaser verifies its release in a job
that runs after the release.
*Alternative: a step before the release that runs the commands on each file.*
It would put loops of shell in the workflow, for a check that nothing can run before a tag is pushed.

### 5. A release is a draft until its files are uploaded, and a published release is left as it is

`gh release create` makes the release in one command.
It creates the release as a draft and uploads the files to it.
When an upload fails, it deletes the draft.
At the end it publishes the release.
A tag that has a published release makes the command fail.
BurntSushi/ripgrep and jqlang/jq create their draft with the same command.
This replaces decision 6 of `oshbx-packaging-linux`, under which a re-run uploaded over a published release.
A user who installed the first build would then find other bytes under the same name later.
*Alternative: `--draft`, and a last step with `gh release edit --draft=false`, the way junegunn/fzf publishes.*
With `--draft`, `gh` leaves the draft when an upload fails, and the workflow has two steps for what one does.
*Alternative: uploading over a published release, as goreleaser/nfpm and aquasecurity/trivy do.*
The owner of the repository chose not to.

### 6. There is no approval gate, and the tools are kept

With `environment: release` and a required reviewer, the job waits until someone approves it.
With one maintainer, that someone is the person who pushed the tag.
It is one line in the workflow whenever a second person can push tags.

GoReleaser drives nFPM in the eight projects read, because they are Go projects that already use it for their binaries.
It doesn't make provenance by itself.
Its documentation adds `actions/attest` after the run.
For a repository of bash scripts it would be a second tool to pin for nothing it builds.
The workflows keep calling nFPM.

An apt or `dnf` repository distributes the packages from a server of the project.
That lies outside what a release workflow does.

### 7. The tarball is `git archive` of the tag, under the name of a source release

A step of each workflow runs `git archive --format=tar.gz` with the prefix `oshbx-X.Y.Z/`,
the command that `stage` runs for the packages.
The same `.gitattributes` leaves the same files out and fills the version in.
`oshbx-X.Y.Z.tar.gz` is the name of a source release in GNU, PyPI and Rust.
It is the project and its version without `v`.
The folder at the top has that name too.
The name is the same on every system and every architecture, since no file of the tree depends on one.
The gzip header of `git archive` has a timestamp of zero, and two runs give the same bytes.
The `package` job builds the tarball once, after it compares the packages.
*Alternative: the "Source code (tar.gz)" link that GitHub adds to each release.*
GitHub makes it outside the workflow, and the verification of this change passes it by.
It changed the bytes of those archives once without notice, in January 2018.
*Alternative: a top-level folder without the version, `oshbx/`.*
Versions extracted into the same folder would merge into one tree.

### 8. Installation has a subheading for each way to install

One block before them downloads every file of the release and verifies it with `sha256sum -c` and `cosign verify-blob`.
`sha256sum -c` fails on a file that `SHA256SUMS` lists and the download left out.
Each subheading verifies its own file with `gh attestation verify`, which takes one file a command,
and gives the commands that install and remove it.
"Debian and Ubuntu" gets the `.deb`, "Fedora" the `.rpm`, and "Other systems" the tarball,
for the systems that the Requirements of the README list apart from those two.
What is the same for each way, the folder of the tree, the links, the profile and the completions,
follows once after the three.
Uninstall points at the subheading of the install for the command that removes.
*Alternative: a subheading for each system.*
Arch, Alpine, NixOS and macOS would repeat the steps of the tarball under four headings.
*Alternative: one list with a branch for each system.*
A reader has to pick a way through it, where a subheading can be found at a glance.

## Risks / Trade-offs

- [The signing, the attestation and the draft run only on a real tag] → A failed run publishes nothing.
  The pull request job covers the build, the identical files and the installs.
- [The bytes could still differ between two runners] → The `package` job compares two builds on every pull request,
  before any release.
- [A new version of git could give other bytes of the tarball for one tag] → A published release is never replaced.
  Each tag keeps the bytes of its run.
- [The identical bytes were not built outside CI yet] → nFPM reads the date from `SOURCE_DATE_EPOCH` in its source,
  and the comparison in the `package` job is the proof.
- [A run is cancelled while it uploads and leaves a draft] → `gh` deletes the draft when an upload fails,
  but not when the run is killed.
  The draft is deleted by hand before the run starts again.
- [A signature or an attestation that no user can verify is published] → The commands of the README are run against the
  first release.
  A bad release is deleted and the tag is released again.
- [The checksums file is signed too, which the agreed list left out] → One more command in the same step
  and one more file on the release.
  The projects read that sign with cosign also sign their checksums file.
- [The release page lists two tarballs,
  the signed one and the source archive of GitHub] → The README downloads the assets by pattern with
  `gh release download --pattern`, which leaves the archive of GitHub out.
