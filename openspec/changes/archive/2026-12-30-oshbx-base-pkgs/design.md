# Design

## Context

See proposal.md for why.
What sets the approach:

- **The base today.**
  `bases/alpine/Dockerfile` runs `apk add --no-cache bash git ca-certificates` on `alpine:3.25.1`,
  23.0 MiB installed in 33 packages.
  Everything else is BusyBox 1.38.
  `# hadolint ignore=DL3018` is on the line, since no version is pinned.
- **The rule of a base.**
  `sandbox-image` says "what oshbx and OpenShell need and nothing more."
  Its description is 466 of the 500 characters that `openspec validate --strict` checks,
  and this repo validates the change and the specs in strict mode.
  With the list it's 490: the four directories of the skeleton
  and the two object formats of `git` move from the description into its scenario `A new sandbox`.
  The formats stay a SHALL in `sandbox-lifecycle`, `push` and `pull`.
- **`bash` is the precedent.** Alpine has `ash`.
  The base installs `bash` so that the agent has a shell it can predict.
- **The sandbox side runs under `sh`.**
  `portability` says it runs under busybox ash,
  "the `sh` of the base," and the job `test-busybox` of CI runs the suite with the applets first on the PATH.
  The other jobs run it under the GNU tools.
- **How Alpine lays the GNU tools down.**
  Each package replaces the link of its applet in place: after the install `/bin/ls` is `coreutils`,
  `/bin/grep` the GNU one, `/usr/bin/awk` `gawk`.
  `/bin/sh` stays `busybox`, through `busybox-binsh`, which no package here touches.
- **Measured on x86_64.**
  With the ten packages, the base is 30.6 MiB in 52 packages.
  All ten are in `main`, so `repositories` stays as it is.

## Goals / Non-Goals

**Goals:**

- A command an agent writes by habit gives the same answer in a sandbox as on a Linux host with the GNU tools.
- A rule for the next request that says why each tool of this change is in and the others are out.

**Non-Goals:**

- A test an agent writes for its repository: `build-base`, the languages, the shells and the image tools.
- An image with glibc.
  The requirement says what a base contains, and a second base meets it its own way.

## Decisions

### 1. The base, not a plugin and not a drop-in

The packages go on the `apk` line of `bases/alpine/Dockerfile`.

*Why not a bundled plugin with a layer:* every user would turn it on to get a working agent.
`A layer adds a harness or a tool` makes ten packages a stranger there.
*Why not `bases/alpine.d/`:* that is the layer of one user.
The user who asked has one, a `toolchain` plugin of 1.2 GiB.
It stays where it is for the rest.
*The base* already decides the shell of the agent.
A userland is the same decision, and a base of your own gets the rule with the spec.

### 2. These ten, and the test for the next one

A tool goes in when all three hold:

1. It isn't in the image, or BusyBox answers a command an agent writes by habit with an error or in silence.
2. It brings no dependency that the base lacks, and it's in `main`.
3. An agent uses it in any repository, not in one kind.

| Stays out | Which of the three it fails |
| --- | --- |
| `build-base`, `pkgconf`, `linux-headers` | 2 (+279 MiB) and 3: a repository that compiles C |
| `cargo`, `rustup`, `go`, `nodejs`, `yarn`, `python3`, `python3-dev` | 2 (+1017 MiB) and 3: mise, uv, pnpm and npm are the plugins for them |
| `zsh`, `fish` | 3: the agent runs `bash` |
| `perl`, `parallel`, `libxml2-utils`, `rsvg-convert`, `imagemagick` | 3 |
| `just` | 2 (3.5 MiB, 15 times `make`) and 3: the runner of one community |
| `patch`, `xz`, `zstd`, `tzdata`, `gcompat`, `wget` | 1 and 3: BusyBox has them, or a repository needs them |
| `file` | 3: few repositories need it |

### 3. The GNU tools as a set, and `/bin/sh` stays ash

The GNU tools replace their applets together.
*Why not `grep` and `gawk` alone, which close the most:* then `sed` is BusyBox where `grep` is GNU,
and half of each is harder to predict than either.
The silent one, `sed -n '0,/x/p'`, is in the set that way.

`/bin/sh` is not an applet link, so nothing here changes it, and the sandbox side keeps its shell.

### 4. `curl` doesn't come with a rule

The static half of the base doesn't contain a network rule, and no plugin names `/usr/bin/curl`.
*Why not a rule for every sandbox:* the policy is the user's.
A host opens to `curl` with a `*.yaml` in `bases/alpine.d/`, as to any binary.

### 5. What checks it

- `tests/sandbox-image.bats`, the test of `Contents of a base`: an `assert_file_contains` per name,
  as the test does for `bash`, `git` and `ca-certificates`.
  The unit suite doesn't run a real tool.
  The test is `What a base holds` today, and takes the name of `Contents of a base`.
- `integration/image/sandbox-image.bats`: `Contents of a base (A command of an agent)`, in the base alone.
  `setup_file` builds it as the first stage of its chain, the first tag of `$STAGE_TAGS`.
  It runs the four commands that fail on BusyBox, and looks for `make`, `curl`, `jq` and `rg` on the `PATH`.
  The package `ripgrep` installs `rg` alone.
  CI runs the suite in its job for the images, on x86_64 and on aarch64.

## Risks / Trade-offs

- [The GNU tools of Alpine are built against musl] → `\d` and a lookahead in a `sed`
  or `awk` regex still differ from a host with glibc.
  `grep -P` and `ripgrep` have an engine of their own.
- [A user's base is built again, then the sandbox images after it] → Once, 7.6 MiB,
  and the former `oshbx-base` tag goes as `Removal of superseded images` says.
- [`curl` in every image reads as network for every sandbox] → No rule names it.
  Decision 4.
- [A script of a plugin liked an applet] → The sandbox side already runs under the GNU tools in every job of CI
  but `test-busybox`.
  The harness layers call their own binaries.
- [The rule "nothing more" loses its edge] → Decision 2 is the test, and the proposal lists what failed it.

## Open Questions

1. Whether OpenCode brings a `ripgrep` of its own for its tools.
   If it does, the `ripgrep` of the base serves the commands the agent writes alone, which is still the case for it.
