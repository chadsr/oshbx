# Proposal

## Why

OpenShell supports macOS on Apple Silicon, with Docker Desktop, and oshbx doesn't.
The README names Linux as the only host and the tests assume it.
The `claude` layer brings a binary for x86_64 alone.
Since `oshbx-host-busybox`, the host side needs few options that the tools of macOS answer differently.
The distance is a bash to refuse, two hash commands, one `stat`, one remedy and two npm packages.

## What Changes

- **The host side runs on macOS on Apple Silicon**, with the tools of macOS and Docker Desktop as the compute driver.
  Only `bash`, `flock` and `jq` come from Homebrew. oshbx stops with a message under a bash older than 4.4.
  It hashes with `shasum` where there is no `sha256sum`.
  It also reads the mode of a directory the BSD way.
  The remedy of the gateway mentions the service of Homebrew next to the one of systemd.
- **The image is built for the architecture of the Mac.**
  The `claude` layer installs the packages of arm64 as well and keeps the binary that runs,
  the one for the architecture of the build first.
  The other layers already bring aarch64 binaries,
  and `tests/image.sh` fails on an image pinned by digest that has no aarch64.
- **CI runs the test suite on macOS**, as it runs it on busybox, on `main` and by `workflow_dispatch` alone.
- **The README** says what a Mac needs, and that Linux means x86_64 or aarch64.
  Intel Macs stay out: oshbx runs only where OpenShell does.

The commands remain as they are.
Nothing is **BREAKING**.

## Capabilities

### Modified Capabilities

- `portability`: the host side runs on macOS, in CI as well.
  The entry point refuses an old bash.
  The README lists macOS and the packages it needs from Homebrew, and says that Linux means x86_64 or aarch64.
- `sandbox-image`: a layer builds on every base on x86_64 and on aarch64.
- `bundled-agents`: both agents run on the base on x86_64 and on aarch64.
- `diagnose`: the remedy of the gateway mentions the service of Homebrew too.

## Impact

Code: `oshbx`, `lib/oshbx/lifecycle.sh`, `lib/oshbx/diagnose.sh`, and `agents/claude/image/`
(`Dockerfile`, `package.json`, `package-lock.json`, `.npmrc`).
Tests: `tests/test_helper.bash`, `tests/bin/openshell`, `tests/image.sh`, and the tests that use `stat -c`.
CI: a `test-macos` job in `.github/workflows/ci.yml`.
Docs: `README.md`, `docs/reference.md`, `agents/claude/README.md`.
Specs: `portability`, `sandbox-image`, `bundled-agents`, `diagnose`.
