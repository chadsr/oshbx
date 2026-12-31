# Proposal

## Why

Saving and restoring what the plugins persist and cache is the slowest part of ending a session or replacing a sandbox.
The sandbox packs each directory with the BusyBox `gzip`, on one thread at about 22 MB/s.
That takes 63 seconds for a directory of 1.1 GB in 24,000 files.
The host then reads the whole archive twice before it trusts it: `gzip -t` and `tar -tzf`, 15 seconds.
A restore reads it twice more on the host and unpacks it in 31 seconds.
On one repository, `oshbx stop` takes 15 seconds, 7.5 of them in the hash of the directories.
The restore step of `oshbx rebuild` takes 45 seconds for that one archive.

## What Changes

- The base image brings `zstd`.
  The sandbox packs with `zstd -T0` and unpacks with `zstd`.
  A directory of 1.1 GB packs in 4 seconds instead of 63, and unpacks in 3.4 instead of 31.
  With the check of the archive, a save takes about 12 seconds instead of 80, and a restore about 11 instead of 46.
- The host doesn't read an archive.
  The sandbox checks the one it makes: it lists the archive to its end and counts the members.
  It tells the host how many bytes it packed, and the host takes the archive only when it received that many.
  At a restore, the sandbox lists and counts the archive before it extracts it.
- A sandbox without `tar` or `zstd` saves nothing, as one without `tar` or `gzip` does today.
  `gzip` is not a fallback.
- **BREAKING**: archives end in `.tzst` instead of `.tgz`. oshbx doesn't read a `.tgz` archive.
  The project is greenfield.
  An install with `.tgz` archives removes them by hand.
- The hash before a save is taken per entry at the top of the directory, in parallel.
  The same tree gives the same hash whatever the order of the filesystem is.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sandbox-volumes`: the name of an archive, and who checks an archive at a save and at a restore.
- `sandbox-image`: a base brings `zstd`.
- `portability`: a sandbox needs `tar` and `zstd`, not `gzip`.
- `sandbox-calls`: the scenario of a stream gives the archive its new name.

## Impact

- Code: `bases/alpine/Dockerfile`, `lib/oshbx/sandbox.sh`
  (`need_tar_gzip`, `pack`, `unpack`, `probe`)
  and `lib/oshbx/state.sh` (`state_entry`, `state_archive`, `state_restore_one`, `state_why_tar`).
- Tests: a mock `zstd` beside those of `docker` and `mise` in `tests/bin`.
  The helpers that read and seed an archive change, and so does every test that gives a `.tgz` path.
  New tests cover a stream that doesn't arrive whole and a sandbox without `zstd`.
  `make test` doesn't need `zstd` on the host: the mock makes a plain `tar` stream.
  `make test-image` and `make test-integration` run the real one.
- Docs and skills: `docs/src/install.md`, `docs/src/writing-a-plugin.md`, `docs/src/configuration.md`,
  the pages of the plugins `mise`, `npm`, `pnpm` and `uv`, and `skills/oshbx-config/SKILL.md`.
- Not in this change: volumes, which don't reach every compute driver.
  Restoring the entries of one sandbox in parallel is out too.
  It saves about 5 seconds per replacement and needs an stderr file per call.
