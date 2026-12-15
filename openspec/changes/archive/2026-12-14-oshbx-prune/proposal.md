# Proposal

## Why

oshbx stops its sandbox after every command and session, so stopped sandboxes pile up: one per repository ever opened.
OpenShell starts them again at boot, and each keeps its image, its volumes and its state file.
Deleting them by hand, one `openshell sandbox delete` at a time, leaves state and volumes behind.

## What Changes

- **`oshbx prune`** deletes every stopped sandbox of oshbx that no session or command uses and whose checkouts are
  as the last push or pull left them, with its state and the volumes of its checkouts.
  A sandbox that holds unsynced work, that cannot be read or that has no state file is skipped and named,
  with the command that deals with it.
- **Sandboxes that are gone** have their state removed, with the volumes of their checkouts.
- **`oshbx prune --volumes`** also removes the volumes of the agents and plugins whose sandbox is gone.
- **A driver hook**, `driver_volumes_rm_orphans`, lets a driver remove those volumes; `plugins/docker` defines it.

No existing command changes, so nothing is **BREAKING**.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `command-interface`: `prune` joins the commands that take no directory, with `--volumes` after it alone.
- `configuration`: `prune` runs with no agent on.
- `sandbox-lifecycle`: the Prune requirement.
- `sandbox-volumes`: the volumes `oshbx prune` removes.
- `setup`: `oshbx prune` leaves the sandboxes of other tools alone, as `setup` and `halt` do.

## Impact

Code: `oshbx`, `lib/oshbx/sync.sh`, `lib/oshbx/lifecycle.sh`, `plugins/docker/plugin.sh`.
Specs and docs: the five above, `README.md`, `docs/reference.md`.
