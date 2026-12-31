# Tasks

## 1. The sandbox side

- [x] 1.1 Add `zstd` to the `apk add` line of `bases/alpine/Dockerfile`.
  Verify that `make test-image` passes, with `zstd` on the `PATH` of a sandbox made from the base alone.
- [x] 1.2 In `lib/oshbx/sandbox.sh`, rename `need_tar_gzip` to `need_tar_zstd`.
  Make it check `tar` and `zstd`, with the message of today.
  Verify with the test of 3.4 that a save without the mock `zstd` prints `the sandbox has no zstd`.
- [x] 1.3 In `lib/oshbx/sandbox.sh`, make `pack` write the archive to a file under `/tmp` with `tar | zstd -T0 -q -o`.
  It lists the file to count the members, and fails when the count isn't what `find` counts less the sockets.
  It prints `oshbx: packed <members> members, <bytes> bytes` on stderr, sends the file and removes it.
  Verify that the tests `sandbox-volumes: A save only when something changed` pass with the mock of 3.1.
- [x] 1.4 In `lib/oshbx/sandbox.sh`, make `unpack` list and count the archive.
  It extracts with `zstd -dc | tar -x -p`, and fails when the directory has fewer entries than the archive lists.
  Verify that `sandbox-volumes: A failed restore removes the sandbox (A copy that doesn't arrive whole)`
  and `(A cache that doesn't arrive)` pass, and the host doesn't read the archive.
- [x] 1.5 In `lib/oshbx/sandbox.sh`, make `probe` hash each entry at the top of the directory in parallel.
  It writes one line per entry, and sorts them before the last hash.
  Verify that `sandbox-volumes: A save only when something changed (Nothing changed)`,
  `(A link recreated)` and `(A file rewritten with the same size)` pass.
  Add to the last a directory that `tar` lists in another order, and verify the same hash.

## 2. The host side

- [x] 2.1 In `lib/oshbx/state.sh`, give an entry the name `<DIR>.tzst`, or `<DIR>.<platform>.tzst` for a cache.
  Update the comment at the top.
  Make `state_why_tar` look for `tar` and `zstd`.
  Verify that `sandbox-volumes: A persisted directory is saved on the machine (The sessions and the history)` expects
  the `.tzst` names.
- [x] 2.2 In `lib/oshbx/state.sh`, make `state_archive` read the `oshbx: packed` line of the call.
  It keeps the archive only when the members are what the probe counted less its sockets,
  and `wc -c` of the file is the number of bytes.
  `gzip -t` and `tar -tzf` go.
  Verify with the new test of 3.3.
- [x] 2.3 In `lib/oshbx/state.sh`, make `state_restore_one` upload and unpack without `gzip -t`,
  `tar -tzf` and the `probe` after the unpack.
  Verify that `sandbox-volumes: A failed restore removes the sandbox` passes.
  In the log of the test, `openshell sandbox exec … probe` doesn't follow an unpack.
- [x] 2.4 In `lib/oshbx/state.sh`, make a restore that finds `<DIR>.tgz` and no `<DIR>.tzst` restore nothing
  and say nothing.
  Verify that `sandbox-volumes: A persisted directory is saved on the machine (An archive of the former name)` passes.

## 3. Tests

- [x] 3.1 Add `tests/bin/zstd`.
  With `-o FILE` it writes what it reads to FILE, with `-d` it prints the file, and `-t` succeeds.
  Add `tests/bin/tar`, which runs the real `tar` but stops its output at `MOCK_TAR_CUT` bytes.
  Add `MOCK_PACK_CUT` to the mock `openshell`, which stops the stdout of a `pack` call at that many bytes.
  Verify that the two mocks are executable and come first on the `PATH` of `common_setup`.
- [x] 3.2 In `tests/test_helper.bash`, make `archive_of` end in `.tzst`.
  Make `saved` read with `tar -xOf` and `saved_state` write with `tar -cf`.
  Rename every `.tgz` in `tests/*.bats` to `.tzst`, in `bundled-harnesses.bats`, `bundled-plugins.bats`,
  `sandbox-calls.bats`, `sandbox-lifecycle.bats` and `sandbox-volumes.bats`.
  Verify that `make test` passes.
- [x] 3.3 Add the test
  `sandbox-volumes: Saved state is data (A stream that doesn't arrive whole): the host receives fewer bytes than the sandbox says it packed, so the save fails and the last whole archive stays`,
  with `MOCK_PACK_CUT`.
  Add
  `(An archive that lists fewer members than the directory contains): the sandbox doesn't send the archive, the save fails and the last whole archive stays`,
  with `MOCK_TAR_CUT`.
  Verify that the first fails before 2.2 and passes after, and that the second passes once 1.3 is in.
- [x] 3.4 Add the test
  `portability: What a sandbox needs (A sandbox without zstd): the save fails, the message names zstd and the two ways out, and the last copy stays`.
  The helper `zstd_fails_pack` makes `zstd` fail at the pack, as in a sandbox without it.
  Verify that it passes after 1.2.
- [x] 3.5 Add `zstd --version` to the tools that `integration/image` runs in the image of `make test-image`.
  Verify that `make test-image` passes, and that the test fails without `zstd` in the base.

## 4. Docs and skills

- [x] 4.1 In `docs/src/install.md` and `docs/src/writing-a-plugin.md`,
  give `tar` and `zstd` as what a sandbox needs to save a directory.
  In `docs/src/configuration.md`, write `.tzst` where it says `.tgz`,
  and say that the sandbox packs with `zstd` and checks the archive itself.
  Verify that `mise exec -- hk check --all` passes.
- [x] 4.2 In `docs/src/plugins/mise.md`, `npm.md`, `pnpm.md` and `uv.md`, and in `skills/oshbx-config/SKILL.md`,
  give the archives the ending `.tzst`.
  Verify that `mise exec -- hk check --all` passes.

## 5. Integration checks

- [x] 5.1 Run `make test`, `make test-image` and `make test-integration`, and verify that they pass.
  The file `integration/gateway/docker-mcp.bats` binds port 8811, which must be free on the host.
  Stop a gateway of Docker MCP that runs there first.
- [x] 5.2 In a throwaway container of the image,
  run `pack` and `unpack` of the sandbox text on a copy of `/usr/lib` and `/usr/bin`.
  Verify that each takes under 15 seconds, and that the directory has every entry of the copy again.
