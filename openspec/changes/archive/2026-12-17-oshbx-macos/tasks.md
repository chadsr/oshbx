# Tasks

The scenarios `Tested on macOS`, `A build on aarch64` and `Alpine on aarch64` are checked outside the bats files,
as `Tested on busybox` isn't.
The job `test-macos` of CI checks `Tested on macOS` alone: its runner has no engine for containers.
`tests/image.sh` on a Mac checks `A build on aarch64` and `Alpine on aarch64`,
and on any host it fails on an image pinned by digest that has no aarch64 (task 4.2).
`tests/portability.bats` was removed on purpose,
so the test of the entry point goes into `tests/command-interface.bats`.

## 1. The host side on macOS

- [x] 1.1 Refuse a bash older than 4.4 in `oshbx`, on the line after `set -euo pipefail`.
      Read `BASH_VERSINFO` and stop with a message.
      It gives the version found and says to put bash 4.4 or newer first on PATH (`brew install bash` on macOS).
      Add its test to `tests/command-interface.bats`:
      it runs the entry point under `/bin/bash` where that is older than 4.4 and skips elsewhere.
      Verify that `bats --print-output-on-failure tests/command-interface.bats` passes here and on a Mac.
- [x] 1.2 Define `sha256sum` as `shasum -a 256` and `sha1sum` as `shasum -a 1` in `oshbx`
      where the commands don't exist.
      Make `stage_hash` in `lib/oshbx/lifecycle.sh` read the names of the files in bash instead of
      `find -exec sha256sum {} +`.
      Define the two the same way in `tests/test_helper.bash`,
      and give `tests/configuration.bats` a loop for the files it hashes.
      Verify that the suite passes with the GNU tools and with the busybox applets first on PATH.
- [x] 1.3 Make `work_dir` in `oshbx` ask `stat -f %Lp` when `stat -c %a` fails.
      Give `tests/test_helper.bash` the mode, the inode and the kind of a file the same way,
      and use them in `tests/configuration.bats`, `tests/sessions.bats` and `tests/pull-recovery.bats`.
      Verify that `bats --print-output-on-failure tests/configuration.bats tests/sessions.bats tests/pull-recovery.bats`
      passes here and on a Mac.
- [x] 1.4 Make the mock of `openshell` in `tests/bin/` look for a leak of standard input through `/proc/self/fd/0` only
      where `/proc` exists.
      Verify that `bats --print-output-on-failure tests` passes on a Mac, with no `LEAK` line in the log of the mock.

## 2. The remedy of the gateway

- [x] 2.1 In `lib/oshbx/diagnose.sh`, end the remedy of the gateway with the service of Homebrew for macOS,
      `brew services list`, and change the line that `tests/diagnose.bats` asserts.
      Verify that `bats --print-output-on-failure tests/diagnose.bats` passes.

## 3. The claude layer on arm64

- [x] 3.1 Add `@anthropic-ai/claude-code-linux-arm64`
      and `@anthropic-ai/claude-code-linux-arm64-musl` to `agents/claude/image/package.json`,
      at the version of the two that are there, and regenerate `package-lock.json` with the `.npmrc` of that folder.
      Say in the comment of `.npmrc` that the packages of the other architecture fail the platform check too.
      Verify that `npm ci --ignore-scripts` in that folder installs the four packages.
- [x] 3.2 In `agents/claude/image/Dockerfile`, mount the folder with the packages instead of the two binaries,
      and try them in order.
      The architecture of the build (`uname -m`) goes first, and within it glibc before musl.
      The other architecture goes last.
      Keep the error that gives the base, and say x86_64 and aarch64 in it.
      Change what `tests/bundled-agents.bats` and `tests/sandbox-image.bats` assert of that file to the new form.
      Verify that `bats --print-output-on-failure tests/bundled-agents.bats tests/sandbox-image.bats` passes,
      that `hk check --all` passes.
      Also verify that on x86_64 the layer builds and `od -An -tx1 -j18 -N2 /usr/local/bin/claude` in it prints `3e 00`,
      the mark of x86_64 in the header of an ELF file.
- [x] 3.3 In `agents/claude/README.md`, say that the layer installs four packages, for x86_64 and for aarch64.
      In `docs/reference.md`, drop the limit that the `claude` agent and the `mise` plugin bring binaries
      for x86_64 alone.
      Verify that `hk check --all` passes.

## 4. CI

- [x] 4.1 Add a job `test-macos` to `.github/workflows/ci.yml`, after `test-busybox`.
      It runs on a push to `main` and by `workflow_dispatch`, on `macos-latest`,
      with `brew install bash flock parallel mise` and a checkout without stored credentials,
      then `mise install --locked bats jq http:bats-support http:bats-assert http:bats-file`
      and `mise exec bats jq -- bats --jobs "$(sysctl -n hw.ncpu)" --print-output-on-failure tests`.
      Fix what the job finds in the host side and in the tests.
      Verify that the job passes on `main` and that `hk check --all` passes.
- [x] 4.2 In `tests/image.sh`, before the builds, fail on an image pinned by digest that lacks `linux/arm64`
      (decision 8 of design.md).
      Run `docker buildx imagetools inspect` on each reference with a digest in the Dockerfiles of `bases/`,
      `agents/*/image/` and `plugins/*/image/`.
      Print the reference that lacks the platform.
      Verify that `tests/image.sh` passes on x86_64.
      Also verify that its error gives the image
      when the digest of the manifest of amd64 of an image is pinned in its place.

## 5. The README

- [x] 5.1 In `README.md`, name macOS on Apple Silicon with Docker Desktop among the requirements.
      Say that `bash`, `flock` and `jq` come from Homebrew there, and that Intel Macs aren't supported.
      In Installation, say that the installer of OpenShell runs the gateway as a service of Homebrew on a Mac.
      A user asks for it with `brew services list`.
      In `docs/reference.md`, where `oshbx halt` is said to belong in a script that runs at boot,
      add a LaunchAgent for macOS.
      Verify that `hk check --all` passes,
      and that each command is one that this change ran or that the documentation of OpenShell gives.
- [x] 5.2 In `README.md`, among the requirements, say that Linux is x86_64 or aarch64,
      as the layers bring binaries for those two alone.
      In `docs/reference.md`, say the same where it lists the hosts that oshbx is tested on.
      Verify that `hk check --all` passes.

## Workflow follow-up

- On a Mac with Docker Desktop, run `tests/image.sh`: it checks `A build on aarch64` and `Alpine on aarch64`.
  Check there that `od -An -tx1 -j18 -N2 /usr/local/bin/claude` prints `b7 00` in the image, the mark of aarch64.
- On the Mac, run `oshbx setup && oshbx diagnose`, a push, a session of `opencode` and one of `claude`, a pull,
  and `oshbx halt` from a LaunchAgent.
- Archive the change once the tasks are complete.
  That merges the deltas into the main specifications.
