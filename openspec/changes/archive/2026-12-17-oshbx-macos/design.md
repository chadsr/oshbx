# Design

## Context

See proposal.md for why macOS is wanted.
The change builds on:

- **oshbx goes on a Mac only as far as OpenShell does.** - **oshbx goes on a Mac only as far as OpenShell does.**
  This change covers the Mac that the installer of OpenShell sets up.
  It has Apple Silicon and Docker Desktop.
  The CLI and the gateway come through Homebrew, where the gateway runs as a service.
  The sandbox runs in the Linux VM of Docker Desktop, so the policy and the sandbox side of oshbx are as on Linux.
- **`oshbx-host-busybox` took the options of GNU alone out of the host side.**
  The code needs three things that a Mac can lack: `sha256sum` and `sha1sum`
  (`shasum` there, which prints the same lines), `stat -c` (`stat -f %Lp` there), and `flock` (a package of Homebrew).
  The job of macOS in CI checks that a Mac has the rest: `grep -z`, `sort -z`, `xargs -r`, `readlink -f`,
  and the `--null`, `-T -` and `--exclude` of its `tar`.
- **The shebang takes the first bash on PATH**, as `portability` requires.
  That one can be older than 4.4.
- **The image is built by the compute driver**, `"$COMPUTE_DRIVER" build` in `lib/oshbx/compute_driver.sh`,
  for the architecture of its daemon, which is the one of the host.
- **The `claude` layer installs two packages of npm**, `linux-x64` and `linux-x64-musl`, and keeps the binary that runs.
  `.npmrc` there has `force=true`, because the package of the other libc fails the platform check of npm. npm has the
  two of arm64 as well, `@anthropic-ai/claude-code-linux-arm64` and `-linux-arm64-musl`.
- **The other layers copy from images**, `opencode` and `mise` from ghcr.io and `node` from Docker Hub,
  each pinned by digest.
  Renovate pins the digest of the index of every architecture (`docker:pinDigests` in `renovate.jsonc`).
  Each upstream has to publish arm64 for the chain to build on a Mac, which `tests/image.sh` checks (decision 8).
- **CI has a job per kind of host already**:
  `test-busybox` runs the suite in a container of Alpine with the `bats` of mise.
  The job for macOS installs with Homebrew what the suite needs.
  It doesn't assume an engine for containers on the runner: the image is built on a Mac, not in CI.
- **`tests/portability.bats` was removed on purpose.**
  CI checks the scenarios of `portability`, and `tests/command-interface.bats` checks those of the entry point.
- **`oshbx-host-busybox` is in the archive.**
  The requirements of `portability` that this change modifies have its wording.

## Goals / Non-Goals

**Goals:**

- A Mac needs nothing from Homebrew but `bash`, `flock` and `jq`.
- One code for Linux, busybox and macOS: no branch on the name of the OS where a fallback does.
- The image of a Mac is the one of arm64, built for that architecture and not emulated.

**Non-Goals:**

- Intel Macs. oshbx runs only where OpenShell does.
- `plugins/podman` on macOS, where Podman runs in a VM of its own.
- An image of amd64 through Rosetta.
- The OpenShell CLI from mise for macOS (`mise.ci.toml`): nothing there runs the image.
- A package for macOS, a formula or a cask of Homebrew.
  It follows `oshbx-packaging-linux`, if it's wanted.
- A file of a LaunchAgent for `oshbx halt`.
  The docs say which it is.

## Decisions

### 1. The tools of macOS, with `bash`, `flock` and `jq` from Homebrew

The host side runs on the tools that come with macOS.
`bash`, `flock` and `jq` come from Homebrew.
*Alternative: the GNU tools from Homebrew* (`coreutils`, `gnu-sed`, `gnu-tar`, `grep`, `findutils`) *first on PATH.*
*Alternative: the GNU tools from Homebrew* (`coreutils`, `gnu-sed`, `gnu-tar`, `grep`, `findutils`) *first on PATH.*
That is eight packages where three are enough.
It also sets a PATH in every shell, IDE and agent that starts oshbx, for call sites the code no longer has.

### 2. The hash commands are functions, and `stage_hash` reads the names in bash

Where there is no `sha256sum`, the entry point defines it as `shasum -a 256`, and `sha1sum` as `shasum -a 1`.
`shasum` prints the same lines and takes `-c`, so `setup.sh` and the stamp of the profiles don't change.
`find -exec` can't call a function, so `stage_hash` reads the names of the files in bash,
with `-print0` and `read -d ''`, instead of `-exec sha256sum {} +`.
That is quick: a stage has a few files.
*Alternative: calling `shasum` under `uname` at each of the seven places.*
It would take a branch per place, where two definitions are enough.

### 3. The mode of the work folder: `stat -c`, and `stat -f` where that fails

`work_dir` asks `stat -c %a` and, when that fails, `stat -f %Lp`, the form of BSD.
GNU and busybox answer the first.
*Alternative: `uname`.*
The name of an OS in the code, for one call.

### 4. An old bash is refused on the second line

Right after `set -euo pipefail`, the entry point reads `BASH_VERSINFO` and stops with a message.
Bash reads a script command by command, and an old bash meets the check before a construct it can't run.
The test runs the entry point under `/bin/bash` where that is old, and skips elsewhere.
*Alternative: a shebang with a fixed path.*
`portability` requires `env bash`, and no path is right on every host.

### 5. One remedy for the gateway, naming both services

The remedy says `systemctl --user status openshell-gateway`, or `brew services list` on macOS.
One string, and one test that holds on every host.
*Alternative: a remedy per OS, chosen with `uname`.*
Code and a test per OS, for one line of advice.

### 6. The image is built for the architecture of the Mac

Docker Desktop builds for the architecture of its daemon, the one of the Mac.
OpenShell runs that image in the same daemon.
`lib/oshbx/compute_driver.sh` doesn't change.
*Alternative: `--platform linux/amd64` on every build and every run, with Rosetta.*
The agents would run under emulation, and OpenShell would have to accept an image of amd64 from a daemon of arm64.
And each layer has an upstream of arm64 anyway.

### 7. The `claude` layer installs four packages and keeps the binary that runs

`package.json` gains `@anthropic-ai/claude-code-linux-arm64` and `-linux-arm64-musl`.
The `force=true` of `.npmrc` makes npm install the four on any platform, whatever their libc or architecture.
The `RUN` mounts the folder with the packages and tries them in order.
The architecture of the build goes first, and within it glibc before musl.
The other architecture comes last, because Docker Desktop with Rosetta runs a binary of x86_64 in a build of arm64.
Tried first, one of x86_64 would win, and the agent would run under emulation.
*Alternative: `optionalDependencies`, the way `@anthropic-ai/claude-code` declares them.* npm leaves out the packages
that fail its platform check.
A base of the user's own with the other libc would then be left without a binary to try.
*Alternative: the package `@anthropic-ai/claude-code` itself.*
It brings a launcher and an install script along with the binary, and the layer installs the binary alone.

### 8. The other layers don't change, and `tests/image.sh` checks that their images have aarch64

Each upstream has to publish arm64 for the chain to build on a Mac, and the digest has to be the one of the index.
A digest of one architecture would put a binary of x86_64 in an image of arm64.
With Rosetta on, the check of the layer would pass on it.
Before it builds, `tests/image.sh` runs `docker buildx imagetools inspect` on each image pinned by digest in the
Dockerfiles of the layers, and fails naming the one that has no `linux/arm64`.
That reads the manifests alone, where Docker on x86_64 is enough.
It runs in `test-image` on every change, where a look by hand is stale at the next digest that Renovate pins.
The `claude` layer is covered without a check: its lock file lists the four packages on every architecture,
and `npm ci` fails wherever one is missing.
*Alternative: a job that builds the chain on a runner of arm64.*
It would see inside the images too, for a runner and minutes on every change.
The host side is bash and reads the same on both architectures, and the suite gains nothing from a runner of arm64.

### 9. CI mirrors `test-busybox`

A job `test-macos` runs on `macos-latest` and installs `bash`, `flock`, `parallel` and `mise` with Homebrew.
As `test-busybox` does, mise then installs `bats`, `jq` and the libraries of bats from the lock file.
It then runs the suite with `bats --jobs`.
The job runs on a push to `main` and by `workflow_dispatch` alone.
A macOS runner is not always assigned before GitHub cancels the job, which blocks every pull request.
It takes no `mise_env: ci`, which adds the OpenShell CLI for Linux alone.
*Alternative: the `bats-core/bats-action` of `test-unit`.*
`kcov` is for Linux alone, and the libraries of bats are in the lock file already.

### 10. The tests get the same fallbacks, and the mock of `openshell` reads `/proc` only where there is one

`test_helper.bash` defines `sha256sum` and `sha1sum` as the entry point does, and gives the mode,
the inode and the kind of a file through `stat -c`, then `stat -f`.
The tests edit files in place through `sed_i`, because the `sed` of BSD takes `-i` only with an extension.
The mock logs a leak of standard input through `/proc/self/fd/0`, so it looks only where `/proc` is.

## Risks / Trade-offs

- [This was planned without a Mac] → The job of macOS in CI checks the host side.
  The image and a real session are checked on a Mac in the follow-up of the workflow.
- [`shasum` is a script of Perl] → `shasum` starts slower than `sha256sum`.
  A stage has a few files, and the hashes run once per command.
  Should macOS drop Perl, `openssl dgst` takes its place behind the same two functions.
- [The macOS job finds differences not listed here] → Each one fails a test in the job, and is fixed where it shows.
  That may be `awk`, `diff` or `sed`.
- [A pinned digest may be of one architecture] → `tests/image.sh` fails on it in `test-image`
  (decision 8), not left to the build.
- [`TMPDIR` can be behind a link] → `work_dir` resolves it with `cd` and `pwd`,
  and the work folder lasts for one command.
  The state is under `~/.local/state`.
- [APFS ignores case by default] → A checkout can't contain two names that differ in case alone.
  The checks of a pull fail safe, as on a filesystem of Linux that ignores case.
- [`oshbx-packaging-linux` edits the README too] → Its edits are in Installation and in Uninstall,
  these are in Requirements and in Limits.
  They are merged by hand where both land.

## Open Questions

- From which version of macOS on.
  The minimum is the one of OpenShell, and `readlink -f` arrived in 12.3.
  The README links to the installation of OpenShell without a minimum of its own.
- Whether a formula of Homebrew follows the packages of Linux.
- Whether `examples/` should hold a LaunchAgent for `oshbx halt`.
