# Design

## Context

See proposal.md for why `oshbx prune` exists.
What the change sits on:

- **The OpenShell CLI is the only way to reach a sandbox.** oshbx has no other way to read what a checkout holds.
- **The state of a sandbox is one file per checkout.**
  `$STATE_DIR/<sandbox>[.<plugin>.<id>].env` holds the tree and the head of the last push or pull.
  `recreate_sandbox` deletes a sandbox without asking only while its checkouts still match them.
- **Locks say what is in use.**
  A command holds the sync lock of its sandbox while it syncs,
  and a session holds a session lock per agent for as long as it runs.
- **The core names no tool.**
  Volumes belong to the driver plugin, and `plugins/docker` is the only one.
  A volume oshbx makes carries OpenShell's labels and nothing that names its sandbox; only its name,
  `<sandbox>-<volume>`, does.

The requirements live in `specs/`.
This document does not restate them.

## Goals / Non-Goals

**Goals:**

- No work is lost, whatever a sandbox holds and however prune fails.
- Every sandbox that stays is named with the command that deals with it.

**Non-Goals:**

- A prompt, a dry run or an age filter.
- Removing a volume of a sandbox that stays.
- Drivers other than Docker.

## Decisions

### 1. One command, with `--volumes` as the opt-in

As `docker system prune` does, `oshbx prune` deletes what holds nothing and leaves the volumes of agents alone
until `--volumes` is given.
Noun subcommands would be a second surface for the same job.

### 2. A sandbox holds no work when its checkouts are as the last sync left them

A checkout is safe to delete when its tree and head are those that its state file records.
That is the check `recreate_sandbox` makes before it deletes a sandbox,
so prune deletes what a rebuild would have deleted anyway.
It is weaker than "equal to the host": work that was pulled stays safe to lose after the host has moved on.

Every other outcome keeps the sandbox: a checkout that differs, one that cannot be read, a sandbox that does not start,
one with no state file.
The message names `oshbx pull` to bring the work back and `openshell sandbox delete` to drop it.

*Alternative: keep such work under a ref, as `discard` does.*
The user set it aside: a sandbox that differs is skipped and named instead.

### 3. Prune starts a stopped sandbox to read it

The checkouts are volumes that only the sandbox can read, so prune starts the sandbox,
runs the check of `unsynced` in the project checkout and in every extra checkout (`holds_work`), and stops it again.
An EXIT trap does the stop, also when a check fails.
A sandbox nothing was ever pushed into is deleted without being started.

### 4. The sync lock is what makes "in use" safe

`prune_one` takes the sync lock without waiting and skips the sandbox with a message when it is held,
where `halt` skips it silently.
It keeps the lock from before it looks for a session until the sandbox is deleted,
so a command or a session that starts meanwhile waits for the lock, then finds no sandbox and makes a new one,
as after any delete.

### 5. The list is read once, in full

Every page is read before anything is touched, so a gateway that does not answer costs nothing.
Only sandboxes that carry the `oshbx-repo` annotation are visited.
The state of a sandbox missing from the list is removed afterwards,
under its sync lock and only when OpenShell confirms the sandbox is gone,
so a sandbox made meanwhile keeps the state its command writes.

### 6. Orphan volumes are found by name

`driver_volumes_rm_orphans` is a driver hook, so the core still names no tool.
It gets on stdin the sandboxes to keep: those of the list, those that still have a state file,
and those whose sync lock a command holds,
because a sandbox in the making has its volumes before it is listed or has a state file.
The Docker plugin removes each volume whose name starts with `<sandbox>-` for a `<sandbox>` not on that list.
A label would say whose a volume is, but the volumes that exist now have none.

### 7. A failure keeps the state

A delete that fails warns with `openshell sandbox delete <name>`,
keeps the state file and makes `oshbx prune` exit with status 1.
A volume still in use is tried for up to 30 seconds and then named with `docker volume rm`.

## Risks / Trade-offs

- [A volume of another tool is named like ours] → Its name must match `osb-<project>-<8 hex digits>`,
  the first eight of the SHA-1 of a repository path.
  Label volumes if oshbx ever shares a Docker with a tool that uses such names.
- [Prune is killed after it starts a sandbox and before it deletes it] → Nothing is lost,
  and `oshbx halt` stops the sandbox at the next boot.
- [Prune was never run against the real gateway] → The tests drive mocks.
  Run it once by hand on a machine whose sandboxes can be lost.
- [`openshell sandbox delete` on a driver other than Docker] → Not verified.
  Deleting is the same in oshbx for every driver; only the volumes are Docker's.
