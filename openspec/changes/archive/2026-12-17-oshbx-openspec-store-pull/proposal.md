# Proposal

## Why

A checkout that a plugin syncs into a sandbox, a store that a repository declares, has no sandbox of its own.
The sandbox of a repository that declares the store has a copy of it.
`oshbx pull` run in the directory of that checkout looks for a sandbox of its own.
It says that there is nothing to pull, and exits with 0.
After a pull at exit that failed, or with conflicts to resolve, that directory is where the user is.
An `oshbx pull` there doesn't bring anything back.
With several repositories that sync one checkout, the user has to go to each one to bring its edits back.

## What Changes

- **`oshbx pull` in the directory of an extra checkout pulls it from the sandboxes that sync it.**
  It pulls the checkout alone and leaves each sandbox as it found it.
  One that runs keeps running, and one that was stopped, and that the pull starts to read, is stopped again.
  A directory with a sandbox of its own is pulled from that one too, as before.
- **The openspec plugin registers each store in the sandbox with the id of the repository and with confirmation.**
  A store without identity metadata in the sandbox registers too.

`oshbx push`, `stop`, `rebuild` and `discard` in the directory of an extra checkout act as before,
on a sandbox of that directory's own.
Nothing is **BREAKING**.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `extra-checkouts`: new requirements say what `oshbx pull` does in the directory of an extra checkout.
- `bundled-plugins`: "The openspec configuration goes in" registers each store under the id the repository declares.

## Impact

Code: `oshbx` and `lib/oshbx/sync.sh`, for extra checkouts of any plugin, and `plugins/openspec/plugin.sh`.
Tests: `tests/extra-checkouts.bats`, `tests/bundled-plugins.bats` and the mock `tests/bin/openspec`.
Docs: `docs/reference.md` and `plugins/openspec/README.md`.
Specs: `extra-checkouts`, `bundled-plugins`.
