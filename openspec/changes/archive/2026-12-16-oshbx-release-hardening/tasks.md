# Tasks

The scenarios of `packaging` are checked by `packaging/stage.sh` and by the workflows.
On a pull request, the `package` job compares two builds of the packages and installs the packages.
The first release shows the signing, the attestation and the draft.

## 1. The same bytes from every build

- [x] 1.1 In `packaging/stage.sh`, make `stage` write the time of the commit to `GITHUB_OUTPUT` as `epoch`,
      next to `version`.
      In `packaging/nfpm.yaml`, set `buildhost` of the rpm to `localhost`.
      Verify that `hk check packaging/stage.sh packaging/nfpm.yaml` passes.
- [x] 1.2 Pass `SOURCE_DATE_EPOCH` from the `epoch` output to the two nFPM steps of the `package` job in
      `.github/workflows/ci.yml` and of `.github/workflows/release.yml`.
      In the `package` job, build each package a second time into `dist-again/` with the same inputs.
      Add a step that fails when a file of `dist/` differs from the file of the same name in `dist-again/`.
      Verify that the job passes on a pull request,
      and that it fails when the second build runs without `SOURCE_DATE_EPOCH`.
- [x] 1.3 Add a step to `.github/workflows/release.yml` and, after the comparison of task 1.2,
      to the `package` job that makes `dist/oshbx_X.Y.Z.tar.gz` with
      `git archive --format=tar.gz --prefix=oshbx_X.Y.Z/ HEAD`.
      Verify that the job passes on a pull request.

## 2. Signatures and one attestation

- [x] 2.1 In `.github/workflows/release.yml`,
      replace the two steps of `actions/attest` and the two that copy their bundles.
      One new step is `uses: sigstore/cosign-installer@881c63bd87e38389154debd8331404ce7ca8a3ab # v4.1.4`,
      which installs cosign v3.1.5 and checks its SHA.
      The other runs `cosign sign-blob --yes --bundle <file>.sigstore.json <file>` for each package and for the tarball.
      The same step writes `SHA256SUMS` over the packages, the tarball and their bundles,
      and signs `SHA256SUMS` the same way.
      Verify that `hk check .github/workflows/release.yml` passes.
- [x] 2.2 Add a step of `actions/attest` with `subject-checksums` set to `dist/SHA256SUMS`,
      after the checksums file is written.
      Verify that `hk check .github/workflows/release.yml` passes.

## 3. The release

- [x] 3.1 Replace the step that creates or uploads the release with
      `gh release create "$TAG" dist/* --verify-tag --generate-notes`.
      That one command creates the release as a draft, uploads the files to it and publishes it.
      Verify that `hk check .github/workflows/release.yml` passes.

## 4. The README

- [x] 4.1 In `README.md`, give Installation a subheading for each way to install.
      "Debian and Ubuntu" gets the `.deb`, "Fedora" the `.rpm`, and "Other systems" the tarball.
      The last is for the systems that the Requirements list apart from those two.
      Under each, verify its file with `gh attestation verify` and give the commands that install and remove it.
      Before them, download every file of the release and verify it in one block.
      After them, keep once what is the same for each way.
      That covers where the tree is, the links, the profile and the completions.
      A package brings the completions, and a tarball or a checkout loads them.
      In Uninstall, point at the subheading of the install for the command that removes.
      Verify that `hk check README.md` passes.
- [x] 4.2 In `README.md`, change the verification commands of Installation.
      Keep `sha256sum -c SHA256SUMS` and `gh attestation verify`.
      Add `cosign verify-blob --bundle SHA256SUMS.sigstore.json` with `--certificate-identity`
      and `--certificate-oidc-issuer`.
      Say what each command proves.
      Verify that `hk check README.md` passes.

## Workflow follow-up

- Push an annotated tag `vX.Y.Z` for the first release.
  Check that the run ends with a published release that lists both packages, the tarball,
  four `.sigstore.json` files and `SHA256SUMS`.
- Extract the tarball and check that its top folder is `oshbx-X.Y.Z/`,
  and that `oshbx --version` prints the tag from it.
- Run the commands of the README against that release.
- Run the workflow of that tag a second time and check that it stops where it creates the release.
