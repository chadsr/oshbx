# Tasks

The `test-busybox` job of CI alone checks the scenario `Tested on busybox`.
The other tests of `tests/portability.bats` check the lint step and the README.

## 1. The host side

- [x] 1.1 Replace the options that GNU alone has in `lib/oshbx/pull.sh`, `lib/oshbx/sync.sh`,
      `lib/oshbx/lifecycle.sh` and `lib/oshbx/setup.sh`: `cp --parents`, `tar --null`, `grep -z`, `cut -z`,
      `sed -z` and `sha256sum --status`.
      Verify that `bats --print-output-on-failure tests` passes with the busybox applets first on PATH
      and with the GNU tools.

## 2. The tests

- [x] 2.1 Take Python and `find -printf` out of `tests/`, and make the `openshell` mock print a finite number of lines.
      Verify with the suite under busybox, started through the `bats` of mise: its shim ignores SIGPIPE.

## 3. The lint

- [x] 3.1 Add the `shellcheck-busybox` step to `hk.pkl` for the sandbox side, and the test that asserts it.
      Verify that the step passes in `hk check --all`.

## 4. CI

- [x] 4.1 Add the `test-busybox` job to `.github/workflows/ci.yml`: the `alpine` base in a container, with bash,
      git and mise from `apk`.
      It gets bats, `jq` and the bats libraries from the lock file by mise.
      The job then runs `bats --print-output-on-failure tests` through `mise exec` with `OSHBX_TEST_BUSYBOX=1`.
      Verify that the job passes on a pull request.

## 5. Docs and specs

- [x] 5.1 Name the tools of GNU or of busybox in `README.md` and `docs/reference.md`,
      and the test that checks the README.
      Verify that `bats --print-output-on-failure tests/portability.bats` passes.
