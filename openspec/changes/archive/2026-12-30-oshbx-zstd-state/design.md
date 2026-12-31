# Design

## Context

See proposal.md for the motivation.
The approach depends on these facts:

- The dispatcher `lib/oshbx/sandbox.sh` runs as POSIX `sh` in the sandbox, under `set -e`,
  from the text oshbx sends on each call.
  `pack` and `unpack` are the only commands that touch an archive, and `probe` hashes the directories before a save.
- Every compute driver gives oshbx the same calls: `exec` with stdout and stderr, `upload` and `download`.
  The archive crosses them and nothing else does, so the archive is the design on every driver.
- `zstd` isn't on every host, and oshbx doesn't add a requirement to the host.
- `rsh` and `sx_to` write the stderr of a call to `$WORK/sandbox.err`, one file per call.
  `state_why_tar` already reads it for a tool the sandbox lacks.
- The base policy makes `/tmp` read-write and denies `/dev/zero`.
- A sandbox made with `from=` or `template=` isn't built by oshbx.
  It already brings `tar` and `gzip` for anything to be saved from it.

Measured on a directory of 1.1 GB in 24,159 entries, on 8 CPUs, in a container of the image:

| Packer | Pack | Unpack | Archive |
| --- | --- | --- | --- |
| BusyBox `gzip -1` (today) | 51 to 63 s | 31 s | 351 MB |
| GNU `gzip -1` | 28 s | | 381 MB |
| `pigz -1` | 8.1 s | 8.9 s | 380 MB |
| `zstd -1 -T0` | 1.4 s | 3.3 s | 361 MB |
| `zstd -3 -T0`, the default | 4.1 s | 3.4 s | 311 MB |
| `zstd -6 -T0` | 7.8 s | 3.7 s | 290 MB |

On the host, `gzip -t` of the archive of today takes 9.3 seconds, and `tar -tzf` takes 7.8.

## Goals / Non-Goals

**Goals:**

- A save of a directory of 1.1 GB in about 12 seconds, and its restore in about 11, on any driver.
- An archive is whole or absent, as today.
- A persisted directory that arrives incomplete removes the sandbox, as today.
- A cache that doesn't arrive is dropped, as today.
- No new tool on the host, and one path for every sandbox.

**Non-Goals:**

- Volumes as a faster way to keep state, since they don't reach the VM compute driver.
- Restoring the entries of one sandbox in parallel (see Decisions).
- A change of what the hash of a save compares, beyond a deterministic order for the parallel probe.

## Decisions

### zstd, at its default level, with every thread

`zstd` is the only packer in the table that is fast at both ends.

The pack of that directory drops from 63 seconds to 4.
The unpack drops from 31 to 3.4.
`pigz` takes about three times longer at each end.
`xz` takes minutes to pack.
`lz4` makes the archive larger, and the upload with it.
The pack is already a few seconds.

The level is the default, `-3`.
Over a save and a restore it is within a second of `-1`.
Packing takes 2.7 seconds more, and the transfer of 50 MB less takes about 2 seconds less.
An archive is 50 MB smaller, and the command has one flag fewer.

`-T0` takes every CPU the sandbox has.
Under a quota, `zstd` uses what there is,
and it is still faster than BusyBox `gzip` on one thread. zstd writes a checksum of the frame by default,
and oshbx doesn't turn it off.

### One path, with a check

`need_tar_gzip` becomes `need_tar_zstd`.
A sandbox without `tar` or `zstd` saves nothing, and the message gives the tool as it does today.
A fallback to `gzip` would keep two packers and two restore paths alive, for the sake of an image nobody builds.
The base brings `zstd`, and a sandbox made with `from=` or `template=` already has a requirement of the same form.

### The sandbox checks the archive, and the host doesn't read one

Today the host reads an archive twice at a save and twice at a restore.
That needs the tool on the host and costs 15 seconds per pass on an archive of 350 MB.
`zstd` isn't on every host, and oshbx doesn't ask the user to install one.
The check moves to where the tool is.

`pack DIR`:

1. `tar -C parent -cf - DIR | zstd -T0 -q -o "$tmp"`, with `$tmp` a file under `/tmp`.
   The archive goes to a file and not to a stream, because the sandbox can only count and test what it wrote whole.
2. `zstd -dc "$tmp" | tar -tf - | wc -l` lists the archive to its end.
   A damaged or cut frame fails there, since the listing runs over the checksum.
   The count must equal what `find DIR | wc -l` gives less the sockets of DIR.
   That catches a `tar` that stopped early, where the `sh` of the sandbox has no `pipefail`.
3. `echo "oshbx: packed <members> members, <bytes> bytes" >&2`, then `cat "$tmp"`, then remove it.

The host runs `sx_to entry.new pack DIR` as today, and reads the line from `$WORK/sandbox.err`.
It takes the archive only when the members are what the probe counted less its sockets, as it compares today.
It also checks that `wc -c` of the file it received is the number of bytes.
Then it renames the archive into place and writes the hash, as today.
The byte count is the one check the sandbox can't do for the host.
It catches a stream that the channel cut short.

Alternatives: a `zstd` on the host keeps the code of today but adds a requirement to the machine,
and not every machine has it.
A `tee` into a count of the stream races the host, since the count ends after the stream.
Without a check, a cut stream replaces the last whole archive.

`unpack ARCHIVE DIR` lists and counts the archive the same way.
It extracts with `zstd -dc | tar -x -p`, and fails when `find DIR | wc -l` is less than the count.
That replaces the two reads on the host and the `probe` the host ran after the unpack,
which is one call fewer per entry.
A persisted directory that fails still removes the sandbox and stops oshbx.
For a cache, the failure is still a warning.

### The probe hashes each entry at the top in parallel

`find -type f -exec cksum {} +` is one process, and takes 3 seconds on that directory.
The first alternative, `find -print0 | xargs -0 -P cksum`, runs in under a second.
But the lines of eight `cksum` processes share one pipe, and a stdio buffer can cut a line in two.
The hash then differs from one run to the next.

Instead, each entry at the top of the directory is hashed by its own `sh`:
`find ENTRY -type f -exec cksum {} + | sort | cksum`.
That writes one line per entry, with its path.
The caller sorts the lines and hashes them once more.
One process writes each line, at its end, and the order of the filesystem doesn't change the hash.
The directory measured has 28 entries at the top, which is the parallelism the measurements used.

### `.tzst` alone

The extension is the one of zstd, so a user
and `tar` know what the file is. oshbx doesn't read a `.tgz` of the former name.
The project is greenfield.
Reading two names would be the second path this change removes.
The layout marker of a sandbox is about its image and mounts, not the format.
A sandbox that exists keeps its directories.
The first save after this change writes the `.tzst` entries once.

### The tests run a mock `zstd`

The mock `openshell` runs the text of the sandbox on the host.
`pack` runs on the host too, where `zstd` may be missing.
A mock in `tests/bin`, beside those of `docker` and `mise`, keeps `make test` free of a new tool on the host.
It writes a pack to its file as the stream comes.
It prints a file for `-d` and succeeds for `-t`.
An archive in a test is a plain `tar` stream, which `saved` and `saved_state` read and write with `tar` alone.
The real packer runs in `make test-image` and `make test-integration`.

### Restoring in parallel is left out

The entries of one sandbox restore one after the other, as today.
With zstd the largest entry takes about 15 seconds, and the others under a second each.
Parallelism saves about 5 seconds per replacement.
It also needs an `rsh` that gives each call its own `sandbox.err`.

## Risks / Trade-offs

- [The sandbox needs room for one archive under `/tmp`] → oshbx removes the file as soon as it sends it, one at a time.
  A pack that fails for lack of room is a failed save of its kind.
  The last copy remains.
- [A pack writes the archive once more] → About 2 seconds for 300 MB,
  against 15 seconds of reads on the host that it removes.
- [The host reads a line on stderr] → The line comes from the one call whose stderr the file contains.
  A pack that prints none fails the save.
  The content of the archive never comes from it.
- [The probe could use `xargs -P`] → It doesn't.
  The probe runs one `sh` per entry, which every `sh` in a base or a `from=` image can do.

## Migration Plan

An install with `.tgz` archives runs `oshbx` once after the change, which saves every directory again as `.tzst`.
The `.tgz` files stay until they are removed by hand.
The state folder also has the records of `plugin-trust`, which are no archive and stay.
A rollback to the former code is symmetric: the former code doesn't read a `.tzst`.
