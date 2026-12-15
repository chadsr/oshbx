# Proposal

## Why

The host side of oshbx used a few options that only the GNU tools have
(`cp --parents`, `tar --null`, `grep -z`, `sha256sum --status`),
so it did not run on Alpine, whose coreutils and findutils are busybox's.
The runtime side turned out to be ten lines in four files.

## What Changes

- **The host side runs where the tools are busybox's**, as on Alpine: files are copied per directory,
  NUL-separated records are read in bash, and checksums are verified with the output dropped.
- **CI runs the test suite in an Alpine container**, where every coreutils tool on PATH is busybox's.
- **The lint reads the sandbox side as busybox ash too**, on top of `sh`.
- **The tests no longer use Python or `find -printf`**, so that they run on that host.
- **The README** names the tools of GNU or of busybox as what oshbx needs.

No command changes, so nothing is **BREAKING**. macOS stays out of scope.

## Capabilities

### Modified Capabilities

- `portability`: the host side runs on busybox; the sandbox side is linted as ash; what oshbx needs on the host.

## Impact

Code: `lib/oshbx/pull.sh`, `lib/oshbx/sync.sh`, `lib/oshbx/lifecycle.sh`, `lib/oshbx/setup.sh`, and `tests/`.
Lint: a `shellcheck-busybox` step in `hk.pkl`.
CI: a `test-busybox` job in `.github/workflows/ci.yml`.
Docs: `README.md`, `docs/reference.md`.
Specs: `portability`.
