# Tasks

Each scenario of the delta gets a test named after it.
`A new sandbox` has one in `tests/sandbox-image.bats`, under the name of no requirement today
(`What a base holds`): it takes the name of `Contents of a base` and asserts each package the requirement lists.
`A command of an agent` gets one in `integration/image/sandbox-image.bats`, in the base alone.
No page lists the packages of a base, so no page changes.

Tasks end with a test or a command.
The unit tests and the lint run in a checkout without Docker.
`make test-image` needs a real one.

## 1. The base

- [x] 1.1 In `tests/sandbox-image.bats`,
      rename `What a base holds (A new sandbox)` to `Contents of a base (A new sandbox)`,
      and make it hold the packages that `Contents of a base` lists: `coreutils`, `findutils`, `grep`, `sed`, `gawk`,
      `diffutils`, `make`, `curl`, `jq` and `ripgrep`, each an `assert_file_contains` as `bash`,
      `git` and `ca-certificates` are.
      Run it first and watch it fail on the names: `bats -f 'Contents of a base' tests/sandbox-image.bats`.
- [x] 1.2 `bases/alpine/Dockerfile`: the `apk` line takes the ten packages after `ca-certificates`.
      The ignore of hadolint stays on the line, and all ten are in `main`, so `repositories` stays as it is.
      Verify: the test of 1.1 passes, and `hk check --all` passes.
- [x] 1.3 In `integration/image/sandbox-image.bats`, add
      `sandbox-image: Contents of a base (A command of an agent): the GNU tools answer, and make, curl, jq and rg are on the PATH of the base alone`.
      It runs on the first tag of `$STAGE_TAGS`, the base that `setup_file` builds from `bases/alpine`.
      In the image, `sh -c` runs `grep -Po '(?<=a)b'` on `ab`, `date -d yesterday +%F`,
      `sed -n '0,/b/p'` on `a` and `b` and `awk 'BEGIN{a[1][2]=1}'`, each compared with what GNU gives,
      then `command -v` for `make`, `curl`, `jq` and `rg`, the binary of the `ripgrep` package.
      Verify: `make test-image` passes.

## 2. The end

- [x] 2.1 `hk check --all`, `make test` and `openspec validate oshbx-base-pkgs --strict` pass.

## Workflow follow-up

- Archive the change, then check that `openspec validate --specs --strict` passes:
  `Contents of a base` is 490 characters as a description in the main spec.
