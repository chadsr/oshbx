# Design

## Context

See proposal.md for why packages are wanted.
The change builds on:

- **The entry point finds everything relative to its own real path.**
  `oshbx` resolves `$0` with `readlink -f`, and reads `lib/oshbx/` and the bundled `bases/` under the folder that names.
  Agents and plugins are links from the configuration folder into wherever the tree lives.
  The tree must stay together.
  `/usr/bin/oshbx` can be a link into it, like the link `~/.local/bin/oshbx` of today.
- **`git archive` already makes a release tree.**
  `.gitattributes` leaves the tests, the workflows and the development configuration out with `export-ignore`,
  and fills the version into the entry point with `export-subst`.
  `command-interface` requires a release archive to report its tag,
  and its test makes that archive from an annotated tag.
- **CI has conventions to keep.**
  `hk check --all` lints the shell, YAML and workflow files;
  the tools are pinned in a mise configuration with a lock file; the actions are pinned by commit,
  and the container of the busybox job by its digest.
  Renovate moves a pin 7 days after its release at the earliest.
- **No tag and no release workflow exist.**
  The OpenShell CLI is installed by its own install script, and no distribution packages it.
- **The completion scripts are three files that no shell finds on its own.**
  `shell-completion` makes `completions/` hold a script each for bash, zsh and fish,
  and each reads the agents folder of the user at every word, so none depends on where it lies.
  A checkout has the user source or link them.
  A package can put them at the paths the shells search.

The requirements are in `specs/`, and this document doesn't restate them.

## Goals / Non-Goals

**Goals:**

- One definition of what a package is, used by both package formats.
- A release is one pushed tag, with nothing assembled by hand.
- The packaging is exercised on every pull request, not only at a release.

**Non-Goals:**

- Packages a distribution would accept into its archive, which need a Debian changelog and a spec file.
- An Arch package.
  Its PKGBUILD is in its own repository and builds from the tag archive,
  which is the same `git archive` this change packages.
- Pre-release tags, a man page, an SBOM.

## Decisions

### 1. nFPM builds both packages from one file

nFPM is one tool, run from its image, and one YAML file that yields the deb and the rpm with the same file list.
It builds one package per run.
Each workflow runs it once per package.
`LICENSE` is in a package twice: in the tree and at `/usr/share/licenses/oshbx/LICENSE`,
the place the nFPM documentation shows.
There the rpm marks it `%license`, and the deb installs it as a regular file.
*Alternative: a `debian/` directory and a spec file, built in containers.*
An inclusion in Debian or Fedora needs exactly that, with twice the files and two build environments,
and it adds nothing to a release artifact.

### 2. The tree goes under `/usr/share/oshbx`, with a link from `/usr/bin`

The tree contains only files that don't depend on an architecture.
The FHS puts such data under `/usr/share`, which lets both packages be `all` and `noarch`.
*Alternative: `/usr/lib/oshbx`.*
The same layout, in the place the FHS reserves for what depends on an architecture.
*Alternative: spreading the tree over the places a distribution uses.*
The entry point would stop finding its libraries and bases.

### 3. The packages are built from `git archive`, not from the checkout

A checkout includes the tests and the workflows.
Installed from it, the entry point reports `unknown`, because the package has no `.git`.
The archive leaves the first out and fills the second in.
*Alternative: replacing the version in the entry point with `sed`.*
A second mechanism for what `export-subst` does.

`/packaging` joins the `export-ignore` list.
The archive and the packages then leave out the files that make them.

### 4. One build script, in two halves, serves CI and the release

A step that runs an image is a `uses:` line, which cannot be in a script.
Both workflows, the `package` job of `ci.yml` and the release workflow, run `packaging/build.sh stage`,
which guards the tag and extracts the `git archive`.
They then run the nFPM steps and the installs with their checks.
The deb is installed on the runner, the rpm by a step that runs a Fedora image.
`packaging/build.sh check` runs after each, on the runner and inside that step.
The checks are written once, in the script, and not in the workflow.
*Alternative: one script that runs the images itself.*
Renovate reads `uses:` lines and not scripts, and the tags would then move by hand.
*Alternative: a reusable workflow.*
The packages would move between jobs as workflow artifacts, and YAML logic escapes the shell lint steps.

Each image step runs as root, since neither image names a user.
The workflow creates `dist/` before them, and the steps after them read from that folder,
or write a file into it and nowhere else, so what they write as root is in the way of nothing.

### 5. A package is tested by installing it

The deb is installed on the runner and the rpm in the step that runs the Fedora image, each with bash-completion,
zsh and fish beside it, and `packaging/build.sh check` runs in the same place.
An install proves what a file list cannot: that the dependencies resolve,
and that the entry point runs from the installed tree and prints the version of its tag.
It also proves that each shell finds its completion script where the package put it.
The entry point loads its libraries before it reads its arguments,
so `oshbx --version` is enough to show they were found.

### 6. A release is a pushed tag, and the workflow makes the GitHub Release

Pushing `vX.Y.Z` runs the release workflow, which builds, attests and runs `gh release create` with generated notes.
When the release exists already, a re-run uploads over it.
*Alternative: a release published by hand, with the workflow attaching to it.*
The release would then be public before its files are, and each release would take two steps.

Only a tag of the form `vX.Y.Z` builds.
`oshbx --version` reports the tag as it is, with its `v`; the packages drop the `v`,
since a deb version starts with a digit.
A pre-release would need its suffix written differently in each format, which rules out pre-releases.

### 7. Each package gets its own attestation, in the job that built it

The release job runs `actions/attest` once per package with that package as the subject,
and copies the bundle each step writes to `<package>.sigstore.json`.
*Alternative: one bundle for both packages.*
One step less, but a file per package is the convention of the `.sigstore.json` suffix, and each verifies on its own.
*Alternative: attesting in a second job.*
The provenance would then describe that job, not the build.

The job's permissions are `contents: write` for the release,
`id-token: write` for the signing certificate and `attestations: write` for the store.
The checkout doesn't store credentials, as in CI.

### 8. The OpenShell CLI is a suggestion

A dependency on `openshell` would make the package impossible to install on every distribution.
As a suggestion it is named where the package manager lists it,
and `oshbx diagnose` names the missing CLI with its remedy.
The packages depend on bash, git and `jq` with the versions the README names.

### 9. nFPM and Fedora run as steps of the workflow, and Renovate follows them

Each workflow runs `ghcr.io/goreleaser/nfpm` and the Fedora image with `uses: docker://`,
at the tag of the current release and at its digest, as the `test-busybox` job names its container,
passing the arguments of nFPM as the `args` of the step.
The `github-actions` manager of Renovate, which the repository already has,
follows every `docker://` reference and moves the tag and the digest together on its own,
under the rule that waits 7 days after a release.
The workflow doesn't install a tool on the runner for it, and the files of tools stay as they are.
*Alternative: the tag alone.*
Renovate follows it the same way, but a tag can be pushed over, and the repository pins its images by digest.
*Alternative: pinning nFPM in the mise configuration.*
A lock file to refresh and a mise step in two jobs, for a tool that only CI uses.
*Alternative: the images in the build script.*
Renovate does not read scripts, so each tag would move by hand or through a regular expression of its own.

### 10. The completion scripts are links into the tree

Each package links `completions/oshbx.bash`,
`completions/_oshbx` and `completions/oshbx.fish` to `/usr/share/bash-completion/completions/oshbx`,
`/usr/share/zsh/site-functions/_oshbx` and `/usr/share/fish/vendor_completions.d/oshbx.fish`.
These are the directories that bash-completion, zsh and fish search by default on a Debian derivative,
on Fedora and on Arch alike, so the external PKGBUILD can install the same way.
The bash script takes the name of the command,
since bash-completion loads a script by that name the first time the command is completed.
The links keep the tree the one copy, as `/usr/bin/oshbx` does.
*Alternative: copying the files.*
It would make two copies that can drift apart, for no gain.
*Alternative: the scripts under `/usr/share/oshbx/completions/` alone.*
No shell looks there, so the package would hold completion scripts that complete nothing.

The packages do not depend on the shells or on bash-completion: where a shell is absent, its script is inert.

## Risks / Trade-offs

- [The attesting and the publishing run only on a real tag] → The pull request job covers the build and the install.
  The first tag shows the rest: a failed run is re-run, and the upload replaces what a first attempt left.
- [The packages are not what a distribution would accept] → A Debian changelog with its `copyright` file,
  and a spec file, can be added for a submission to Debian or Fedora, and this change doesn't stand in their way.
- [Renovate proposes no bump for one of the images,
  or moves its tag without its digest] → Its first run after the change shows whether it follows both, digest included.
  An image it leaves alone is updated by hand and named here.
- [The image steps run as root and own what they write] → `dist/` is made before them by the workflow,
  and the steps after them read from it, or write a file into it and nowhere else.
- [The deb is installed on an Ubuntu runner alone] → Every Debian derivative shares apt,
  and the dependency metadata is the same everywhere.
- [A shell on a distribution does not search the directory of its link] → The pull request job runs the shells of Ubuntu
  and of Fedora after each install, so it shows.
  Debian's zsh has a directory of its own, `/usr/share/zsh/vendor-completions`, for the deb alone if needed.
- [The maintainer address is public in the package metadata] → Both formats require one,
  and the address to publish under is chosen when the configuration is written.
- [A re-run makes a second attestation per package] → A verification accepts either,
  and the bundle on the release is replaced.

## Open Questions

- Whether the README mentions the Arch package once it exists, and under what name.
