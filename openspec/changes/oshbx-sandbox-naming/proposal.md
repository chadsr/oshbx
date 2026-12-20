# Proposal

## Why

A sandbox's name has room for five characters of the name of its directory.
The rest is a hash of eight hex digits and the prefix of the tool's former name, `osbox`, which no code looks for.
A user can read those five characters, in `oshbx ls` as in what `openshell` prints.
Telling the repository of a sandbox is the one thing that name is for.
The gateway takes 19 characters, not 18,
and eight hex digits are more than a small fleet needs to tell two directories with the same name apart.

## What Changes

- **The name gives the repository away.**
  `<the first 12 characters of the name of the directory>-<the first 6 hex digits of the hash of its path>`,
  19 characters at most, and without a prefix.
  `openshell-1a2b3c`.
  `my-project-na-9f3e21`.
- **A name two repositories would share stops oshbx.**
  The state file of a name records a directory.
  When it's another one, oshbx stops and gives the two.
  Today it pushes one repository into the sandbox of the other, since it never reads that record for the main checkout.
- **oshbx knows its files by where they are.**
  The state files stay `<sandbox>.env` and the rest in `oshbx-sync/`.
  The pattern of a sandbox's name selects them, from one place, and each file of the state home gets that check.
- **The repository quotes the old style nowhere.**
  The code, the tests, the documentation, the specs and the archived changes say the new name alone.
- **BREAKING:** an installation that has sandboxes loses track of them. oshbx makes a new sandbox for each repository.
  The old sandboxes, state files and refs remain until a user removes them by hand.
  They don't carry over.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sandbox-lifecycle`: `Name of a sandbox` gives the new name.
  The capability gains `A name two repositories share`.

## Impact

- **Code:** `oshbx` (the name, the stop, the pattern of the name) and `lib/oshbx/sync.sh` (`prune`, `checkout_holders`).
- **Tests:** `tests/test_helper.bash` and `tests/sandbox-lifecycle.bats`.
  In `integration/gateway/`, `sandbox-lifecycle.bats` proves the name at the real gateway.
- **Specs:** the main spec of the delta, and the archived changes `oshbx-core`,
  `oshbx-prune` and `oshbx-openspec-store-pull`, which quote the old style.
- **Order:** apply it after `oshbx-openshelld-ci` and `oshbx-local-state` are archived.
  The first brings `integration/`, whose file takes the cases of this change.
  The second removes every volume of a sandbox.
  After it, a name is in the sandbox, in its files and in its refs.
