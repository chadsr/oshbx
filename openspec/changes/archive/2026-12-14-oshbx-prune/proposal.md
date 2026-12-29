# Proposal

## Why

oshbx stops its sandbox after every command and session, so stopped sandboxes pile up: one per repository ever opened.
OpenShell starts them again at boot, and each one keeps its image and its state file as well as its volumes.
Deleting them by hand, one `openshell sandbox delete` at a time, leaves their state and volumes behind.

## What changes

- **`oshbx prune`** deletes every stopped sandbox of oshbx that no session or command uses.
  Its checkouts must be as the last push or pull left them.
  The delete takes the sandbox's state and the volumes of its checkouts. oshbx skips a sandbox that holds unsynced work,
  that it can't read or that has no state file.
  It prints the name of each with the command that deals with it.
- **Sandboxes that no longer exist** have their state removed, with the volumes of their checkouts.
- **`oshbx prune --volumes`** also removes the volumes of the agents and plugins whose sandbox no longer exists.
- **A driver hook**, `driver_volumes_rm_orphans`, lets a driver remove those volumes.
  `plugins/docker` defines it.

The change adds `oshbx prune` and leaves every other command alone.
Nothing is **BREAKING**.

## Capabilities

### New capabilities

None.

### Modified capabilities

- `command-interface`: `prune` joins the commands that take no directory, with `--volumes` after it alone.
- `configuration`: `prune` runs without an agent on.
- `sandbox-lifecycle`: pruning.
- `sandbox-volumes`: the volumes `oshbx prune` removes.
- `setup`: `oshbx prune` leaves the sandboxes of other tools alone, as `setup` and `halt` do.

## Impact

Code: `oshbx`, `lib/oshbx/sync.sh`, `lib/oshbx/lifecycle.sh`, `plugins/docker/plugin.sh`.
Specs and docs: those five, `README.md`, `docs/reference.md`.
