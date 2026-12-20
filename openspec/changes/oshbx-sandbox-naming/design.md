# Design

## Context

- See `proposal.md` for the motivation.
- **The name now.**
  `oshbx` lower-cases the name of the top level's directory,
  and turns every run of characters that aren't a letter or a digit into one `-`.
  It strips the dashes at both ends, with `repo` when the result is empty.
  It cuts the rest to 5 characters.
  The name adds a prefix and 8 hex digits of the SHA-1 of the path.
  The whole name of the directory goes to the checkout's path, `/sandbox/<name of the directory>`, which has no limit.
- **The limit.**
  `MAX_ROUTABLE_NAME_LEN` is 19 in OpenShell (`crates/openshell-server/src/grpc/validation.rs`), at `main`,
  at v0.1.13 and at the commit the desktop daemon locks.
  The name is one of three segments in a DNS label of 63 characters.
- **What the gateway refuses.**
  `validate_dns1123_label` takes lower-case letters, digits and `-` alone.
  It refuses a `-` at either end and `--` in a row.
  The cleaning gives one `-` to a run of characters that aren't a letter or a digit,
  a dash the directory itself has next to them included, because `tr -s` squeezes the dashes: `a-_b` is `a-b`.
  The part of the directory starts with a letter or a digit, and the `sed` after the cut removes the dashes at its end,
  so the name has neither.
- **What has the name.**
  - The state home: `<name>.env`, `.conflicts`, `.sync.lock`, `.<harness>.<pid>.lock`, and `<name>.<plugin>-<id>.env`,
    `.conflicts` and `.lock` for the extra checkouts.
  - The refs: `refs/oshbx-sync/<name>`, with `.host`, `.sandbox`, `.merged` and `.discarded-<timestamp>`.
  - The saved state: `<name>.state`, a directory that `oshbx-local-state` brings.
- **The annotation `oshbx-repo` finds the sandboxes.** The name plays no part in that.
- **The state home in both directions.**
  `prune` goes from the name the gateway lists to the state file (`forget_gone`),
  and `pull` from the state file to the name (`pull_holder` cuts at the first dot).
  The stem of a state file has to be the sandbox's name for that.
- **The selection of the files now.**
  The globs select by the prefix: in `prune` for the state files and for the directories of the saved state,
  and in `checkout_holders` for the state files.
  The regular expressions select by the old pattern, five characters, and eight hex digits.
- **The directory in the state file.**
  The state file records `dir=`, and only `checkout_holders` reads it.
- **Order.**
  `oshbx-openshelld-ci` brings `integration/`, bats files that run against the real `openshelld`.
  `oshbx-local-state` applies before this change, and after it oshbx doesn't make a volume of a sandbox.
  A name is then in the sandbox, in its files, in its refs and in the directory of its saved state.
  The tree still has the uncommitted work of `oshbx-volumes-optional`, which that change replaces.
- **The tests now.**
  `sb_name` in the test helper cuts the name of the directory without cleaning it,
  while `sb` and `made_sandbox` build the path of the checkout from the raw name,
  and the cases use directory names that the cleaning leaves as they are.
  The files of `integration/gateway/` run against the real `openshelld`, and none of them has a case on the name.

## Goals / Non-Goals

**Goals:**

- A user reads the repository of a sandbox from its name, in `oshbx ls` as in what `openshell` prints.
- A collision stops oshbx before it pushes.
- Each file of the repository says the new name alone.

**Non-Goals:**

- A sandbox, a state file, a ref or a directory of saved state that the old name made doesn't move to the new name.
  It's greenfield.
- Renaming the marks of `oshbx`, such as the state home and the annotation.
  None of them is in the name.
- Another hash than SHA-1, or an encoding in base 36.

## Decisions

### 1. The split of the 19 characters

The gateway takes 19.
One character goes to the `-` and six to the hash.
The twelve that remain go to the directory.
The hash of six hex digits has 24 bits.
Among five repositories with the same name, ten pairs, two share a hash once in about 1.7 million tries.
With four digits, it's once in about 6,500.
Among a dozen such groups, with 120 pairs, it's once in about 140,000 against once in about 550.
A collision is an error and not a loss (decision 2), and the fleets are small.
That many digits are enough, and four are thin.
The first six digits are as unique as any six.
The whole hash appears nowhere, so a slice of the first and the last digits would help nobody to compare.
Base 36 would give a digit more, and it needs a loop of arithmetic in bash.
The hash of the path remains, since it's what separates two directories with the same name.

The cut to 12 can end at a `-`.
The `sed` after the cut removes it, as now: `abc-def-ghi-jkl` gives `abc-def-ghi`.
What is left is never empty, because the first character of the cleaned name is a letter or a digit.

### 2. The stop on a state file of another repository

The stop is in `oshbx`, after the name and `STATE` are computed and before the first `cd`:
when the state file exists and its `dir=` isn't `$TOP`, oshbx stops and gives the two directories.
`save_state` writes `$PWD` after `cd -- "$TOP"`, which is `$TOP`, so the two compare.
A repository that moved has another path, and with it another hash and another name. git gives one path,
the physical one, for one repository, and the tests write `dir=` through `real_path` for that reason.
The stop comes before the `case` on the command, so a session, `push`, `pull`, `rebuild` and `discard` all get it.
The sandbox of that name isn't the one of this repository, and there's nothing to discard or to rebuild.

Alternatives:

- Ask the gateway and compare the annotation `oshbx-repo`.
  The gateway has to answer, and it says nothing about a sandbox that's gone.
  The state file is local and there first.
- Give the second repository a name of its own.
  It costs characters of the readable part and needs a record of the names taken.
  At the odds above, a stop is enough.

### 3. The pattern of a name, in one place

The state files keep their stems.
The globs lose the prefix, and one pattern selects what's a sandbox's:

```bash
SANDBOX_NAME_PATTERN='[a-z0-9-]{1,12}-[0-9a-f]{6}'
```

- `prune`, the state files: `^P$`.
- `prune`, the directories of the saved state: `^P$` too, once `.state` is cut from the name.
- `checkout_holders`, the extra checkouts: `^P\.<plugin>-<id>\.env$`, as now with the old pattern.

A stray `notes.state` would make `prune --state` forget a sandbox `notes` without the pattern.

“The stem of the main state file has no dot” would be shorter, and would let that stray file through.
The state files of the old name don't match the pattern, so `prune` doesn't select them (see Risks).

### 4. The archives

- Files of the archive quote the old style:
  - `2026-12-11-oshbx-core/specs/sandbox-lifecycle/spec.md`
  - `2026-12-14-oshbx-prune/design.md`
  - `2026-12-17-oshbx-openspec-store-pull/design.md` and `tasks.md`

  Each says the new style.

### 5. The tests

- **The unit suite cleans the name of a directory once.**
  `sb_base` in `tests/test_helper.bash` cleans it as `oshbx` does.
  `sb_name` takes the first 12 characters of it, and so does the path of the checkout,
  which `sb` and `made_sandbox` build, since the checkout keeps the cleaned name and the state file records it.
  A case can use a directory such as `_My_Project Number (2)-x`.
- **`integration/gateway/sandbox-lifecycle.bats` proves the name at the real gateway.**
  It puts the repository in `oshbx-_sandbox-lifecycle`, a dash next to an underscore.
  The gateway lists `oshbx-sandbo-<6 hex digits>`, 19 characters, and `oshbx ls` prints it.

## Risks / Trade-offs

- [Repositories get the same name] → The stop of decision 2.
  The way out is a new name for one of the directories.
- [A sandbox, a state file or a ref of the old name is still there] → The pattern doesn't select it.
  `prune` still lists an old sandbox by its annotation.
  It doesn't find a state file, and keeps the sandbox as it keeps any sandbox oshbx doesn't know,
  with the command that removes it.
- [19 is the limit] → The gateway accepts 19, and the tests of OpenShell say so.
  A limit that drops later cuts the readable part of every name at once.
- [The name fails at the real gateway] → The case of `integration/` fails in the job.
- [A blank in the path of the repository] → The end-to-end case of task 1.3 runs in `_My_Project Number (2)-x`.
  A failure in it that isn't about the name is a bug of quoting, to fix in that task.

## Migration Plan

None.
What the old name made doesn't move to the new name.
A user removes it by hand: `openshell sandbox delete` for each sandbox and `rm` for the files in `oshbx-sync/`.
