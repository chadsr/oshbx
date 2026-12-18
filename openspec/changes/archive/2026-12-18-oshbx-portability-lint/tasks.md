# Tasks

## 1. The options that macOS lacks

- [x] 1.1 Add the `macos-gnu-flags` step to `hk.pkl`: each file of the host side as the `run:` script of a job on macOS,
      read by jactionlint from stdin.
      Verify that `hk check --all --step macos-gnu-flags` passes,
      and fails on a file under `lib/oshbx/` that calls `sed -i` without a suffix.
- [x] 1.2 Add `.github/jactionlint.yaml` with the rule at the level of an error.
      Verify that jactionlint fails on a workflow whose job on macOS calls `sed -i` without a suffix,
      and passes on `.github/workflows/ci.yml`.

## 2. The parse with dash

- [x] 2.1 Add the `sh-parse` step to `hk.pkl` for the sandbox side and the helper scripts of the layers.
      Verify that `hk check --all --step sh-parse` passes, and fails on a file whose syntax `sh` refuses.

## 3. The whole lint

- [x] 3.1 Verify that `openspec validate oshbx-portability-lint --strict` and `hk check --all` pass.
