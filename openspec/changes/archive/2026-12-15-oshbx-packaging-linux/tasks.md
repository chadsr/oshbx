# Tasks

The scenarios of `packaging` and of the new requirement of `verification` are checked by `packaging/stage.sh`
and by the workflows, not by a bats file.
Their test is the `package` job of a pull request, since the packages are built and installed in CI alone.

## 1. The package definition

- [x] 1.1 Write `packaging/nfpm.yaml`: `oshbx`, `arch: all`, `platform: linux` and `release: 1`.
      The version comes from an environment variable.
      Use the MIT license, the homepage of the repository and the description of the README.
      The maintainer is a contact address meant for publishing.
      Stage the tree under `/usr/share/oshbx`, with `/usr/bin/oshbx` linked to `/usr/share/oshbx/oshbx`.
      Link the three completion scripts to the paths the spec gives.
      Put `LICENSE` once more at `/usr/share/licenses/oshbx/LICENSE`, marked as a license file of the rpm.
      The dependencies and the suggestion of `openshell` are those the spec gives.
      Add `/packaging export-ignore` to `.gitattributes`.
      Verify that `hk check --all` passes.
      Also verify that the packages the nFPM step of task 3.1 makes from it have what the scenarios of `packaging` say.
      That is the contents, the links, the names, the architecture and the dependency fields.

## 2. The build script

- [x] 2.1 Write the `stage` half of `packaging/stage.sh`.
      It stops on a tag that is not of the form `vX.Y.Z`, and takes version `0.0.0` where no tag is.
      It extracts `git archive HEAD` into a staging folder.
      Verify that the staging folder contains the files of the archive and none of `packaging/`, `tests/` or `.github/`,
      and that `hk check --all` passes.
- [x] 2.2 Write the `check` half of `packaging/stage.sh`.
      It checks an installed package, on the runner after the deb and inside the Fedora step after the rpm.
      It takes the version to expect as its argument, where there is one.
      It checks that `readlink -f /usr/bin/oshbx` prints `/usr/share/oshbx/oshbx`.
      `oshbx --version` must exit with status 0 and print that version, or any version where none is given.
      Each of the three completion paths must lead to its file under `/usr/share/oshbx/completions/`.
      Bash, zsh and fish must offer the commands of oshbx from the scripts at those paths.
      Verify that `hk check --all` passes.
      Once the job of task 3.1 runs, verify that it fails
      when a dependency the package does not have is added on purpose.
      It must fail too when a completion link is left out.

## 3. CI

- [x] 3.1 Add a `package` job to `.github/workflows/ci.yml`, after `lint`.
      It begins with a checkout without stored credentials, `packaging/stage.sh stage` and a `dist/` it creates.
      Then two steps `uses: docker://ghcr.io/goreleaser/nfpm:<tag>@sha256:<digest>`, one per package,
      at the current release tag and at its digest, that pass the version and run nFPM into `dist/`.
      Then a step that installs the deb with `apt-get install`, with bash-completion, zsh and fish beside it,
      and runs `packaging/stage.sh check`.
      Last a step `uses: docker://fedora:<tag>@sha256:<digest>` that installs the rpm with `dnf install`,
      with the same three packages, and runs `packaging/stage.sh check` inside the container. nFPM is not installed on
      the runner.
      Verify that the job passes on a pull request, and that `hk check --all` passes.

## 4. The release workflow

- [x] 4.1 Write `.github/workflows/release.yml`, on a pushed tag `v*`.
      It runs a checkout of the whole history without stored credentials, then the steps of the `package` job,
      from `stage` to `check`, with the tag passed to each `check`.
      Then one step of `actions/attest` per package, pinned by commit, with the package as its subject,
      and each bundle copied to `<package>.sigstore.json` in `dist/`.
      Then `SHA256SUMS` over the files of `dist/`.
      Last, `gh release create` with `--verify-tag` and generated notes,
      or `gh release upload --clobber` where the release exists.
      Give the job `contents: write`, `id-token: write` and `attestations: write`, and no other permission.
      Verify that `hk check --all` passes, with zizmor and arbitre on the new workflow,
      and that its steps from `stage` to `check` are those of the `package` job.

## 5. The README

- [x] 5.1 In `README.md`, add to Installation how a package is installed from the releases with `apt` and with `dnf`.
      Say that the agents and plugins are linked from `/usr/share/oshbx` after that.
      Bash, zsh and fish then complete `oshbx` with nothing sourced or linked.
      Also add how a release is verified:
      `sha256sum -c SHA256SUMS` and `gh attestation verify <package>` against the repository.
      Add to Uninstall how the packages are removed.
      Verify that `hk check --all` passes,
      and that each command is one the release workflow or `packaging/stage.sh` runs.

## Workflow follow-up

- Check that the first run of Renovate after the change offers a bump of the nFPM image and of the Fedora image.
  The tag and the digest move together.
- Push an annotated tag `vX.Y.Z` for the first release.
  `git archive` fills the version in from an annotated tag alone.
  With a lightweight tag, `oshbx --version` prints `unknown`,
  and the `check` of the release workflow stops before anything is published.
  Check that its release contains both packages, both bundles and `SHA256SUMS`.
  Check that `sha256sum -c SHA256SUMS` and `gh attestation verify <package>` pass for each package,
  and that an installed package prints `oshbx vX.Y.Z`.
- Run the commands of the README for installing, verifying and removing against that release.
- Archive the change once the delta specs are agreed on.
  That merges them into the main specifications.
