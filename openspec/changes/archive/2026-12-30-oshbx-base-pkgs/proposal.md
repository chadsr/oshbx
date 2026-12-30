# Proposal

## Why

The base has BusyBox and `bash`, and nothing an agent uses beyond that.
An agent writes the GNU tools by habit, and on BusyBox 1.38 the habit fails.
`grep -P`, `grep --exclude-dir`, `date -d yesterday`, `find -printf`, `find -execdir` and `xargs -d` are errors.
An `awk` with an array in an array, `sed -z` and `sed -s` are errors too.
And `sed -n '0,/x/p'` doesn't print a line, and exits 0.
Of 22 such commands, 13 fail, and one of those fails in silence.
`curl`, `jq`, `ripgrep` and `make` aren't in the image at all.

The base already made this call once: it installs `bash` where Alpine has `ash`,
so that the agent has a shell it can predict.
A userland it can predict is the same call, and it adds 7.6 MiB.

## What Changes

- **The GNU tools take the place of the BusyBox applets**: `coreutils`, `findutils`, `grep`, `sed`,
  `gawk` and `diffutils`.
  Each replaces the link of its applet, so `grep`, `sed`, `ls` and `date` are GNU's from now on.
  `/bin/sh` stays ash, as `portability` says.
- **`make`, `curl`, `jq` and `ripgrep` are in the base.**
  `curl` reaches a host only through a rule that specifies its binary, as every binary does:
  the static half of the policy doesn't change.
- **The rule of a base widens**: what oshbx, OpenShell and an agent session need.
  The base is 30.6 MiB installed on x86_64, from 23.0.
- Non-goals: the rest of a toolchain.
  `build-base`, `pkgconf`, `linux-headers`, the languages and their `-dev` packages, the shells, `perl`, `parallel`,
  `libxml2-utils`, `rsvg-convert` and `imagemagick` stay in a plugin or in `bases/alpine.d/`, where they are today.
  `just`, `file`, `patch`, `xz`, `zstd`, `tzdata`, `gcompat` and `wget` stay out too.

Nothing is **BREAKING**.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `sandbox-image`: `Contents of a base` lists the GNU tools in place of the applets of BusyBox, and `make`, `curl`,
  `jq` and `ripgrep`.
  Its new scenario says what a command of an agent answers in a sandbox made from a base alone.

## Impact

- **Code:** the `apk` line of `bases/alpine/Dockerfile`.
  The core and the plugins are unchanged, and the ten packages are all in `main`.
- **Tests:** `tests/sandbox-image.bats`, on the test of `Contents of a base`,
  and `integration/image/sandbox-image.bats`, with the new scenario.
- **Docs:** none.
  No page lists the packages of a base, and `lib/oshbx/sandbox.AGENTS.md` stays right:
  the agent has no root and installs what it needs under its home.
- **Renovate:** nothing.
  The line pins no version.
- **Policy:** unchanged.
- **Images:** the hash of the base changes. oshbx builds the base again once, and then the sandbox images after it.
  A base of your own answers the widened rule by itself.
  On an image with glibc, five of the six GNU tools are there from the start.
- **Order:** none.
