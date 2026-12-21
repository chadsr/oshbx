# Proposal

## Why

The host side of oshbx used options that the GNU tools alone have
(`cp --parents`, `tar --null`, `grep -z`, `sha256sum --status`),
so it didn't run on Alpine, whose coreutils and findutils are busybox's.
The runtime side turned out to be ten lines in four files.

## What changes

- **The host side runs where the tools are busybox's**, as on Alpine. oshbx copies files per directory,
  bash reads NUL-separated records, and it verifies checksums with the output dropped.
- **CI runs the test suite in an Alpine container**, where every coreutils tool on PATH is busybox's.
- **The lint reads the sandbox side as busybox ash too**, on top of `sh`.
- **The tests no longer use Python or `find -printf`**, so that they run on that host.
- **The README** gives the tools of GNU or of busybox as what oshbx needs.

The commands remain as they are, and nothing is **BREAKING**. macOS is out of scope.

## Capabilities

### Modified capabilities

- `portability`: the host side runs on busybox.
  `shellcheck` lints the sandbox side as ash.
  The README says what oshbx needs on the host.

## Impact

Code: `lib/oshbx/pull.sh`, `lib/oshbx/sync.sh`, `lib/oshbx/lifecycle.sh`, `lib/oshbx/setup.sh`, and `tests/`.
Lint: a `shellcheck-busybox` step in `hk.pkl`.
CI: a `test-busybox` job in `.github/workflows/ci.yml`.
Docs: `README.md`, `docs/reference.md`.
Specs: `portability`.
