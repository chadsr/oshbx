# Design

## Context

See proposal.md for why `oshbx prune` exists.
The change starts from these facts:

- **OpenShell's command-line tool is oshbx's access to a sandbox.** oshbx has no other way to read the content of a
  checkout.
- **The state of a sandbox is one file per checkout.**
  `$STATE_DIR/<sandbox>[.<plugin>.<id>].env` holds the tree and the head of the last push or pull.
  `recreate_sandbox` deletes a sandbox without asking while its checkouts still match them, and at no other time.
- **Locks say what's in use.**
  A command holds the sync lock of its sandbox while it syncs,
  and a session holds a session lock per agent for as long as it runs.
- **The core refers to no tool.**
  Volumes belong to the driver plugin, and `plugins/docker` is the one that exists.
  A volume oshbx makes has OpenShell's labels and no label that gives its sandbox.
  The name of the volume, `<sandbox>-<volume>`, includes the name of the sandbox.

The requirements live in `specs/`, which this document doesn't restate.

## Goals / non-goals

**Goals:**

- prune keeps all the work, whatever the content of a sandbox and in every kind of failure.
- prune names each sandbox that it leaves and gives the command that deals with it.

**Non-Goals:**

- A prompt, a dry run, or an age filter.
- Removing a volume of a sandbox that stays.
- Drivers other than Docker.

## Decisions

### 1. One command, with `--volumes` as the opt-in

As `docker system prune` does, `oshbx prune` deletes what has no content and leaves the volumes of agents alone
until `--volumes` appears on the command line.
Noun subcommands would duplicate the command.

### 2. A sandbox whose checkouts match the last sync has no work

A checkout is safe to delete when its tree and head are those that its state file records.
That is the check `recreate_sandbox` makes before it deletes a sandbox,
so prune deletes what a rebuild would have deleted anyway.
It's weaker than “equal to the host”: work from a pull remains safe to lose after the host has moved on.

A checkout that differs, one that oshbx can't read,
a sandbox that doesn't start and one without a state file have the same result: prune leaves that sandbox alone.
The message names `oshbx pull` to bring the work back and `openshell sandbox delete` to drop it.

*Alternative: keep such work under a ref, as `discard` does.*
The user set the alternative aside, because prune skips a sandbox that differs and names it instead.

### 3. Prune starts a stopped sandbox to read it

Because the sandbox alone can read the checkouts,
prune starts the sandbox to run the check of `unsynced` in the project checkout
and in every extra checkout (`holds_work`).
It stops the sandbox again afterwards.
An EXIT trap stops the sandbox, and it runs when a check fails too. prune deletes a sandbox
that never got a push without starting it.

### 4. The sync lock is what makes “in use” safe

`prune_one` takes the sync lock without waiting and skips the sandbox with a message when it's held,
where `halt` skips it without a word.
It keeps the lock from before it looks for a session until it has deleted the sandbox,
so a command or a session that starts meanwhile waits for the lock, then doesn't find the sandbox and makes a new one,
as after any delete.

### 5. One full read of the list

prune reads every page before it touches anything,
so a gateway that doesn't answer makes it stop before it changes anything.
The command visits the sandboxes with the `oshbx-repo` annotation alone. prune removes the state of a sandbox missing
from the list afterwards, under its sync lock and after OpenShell confirms that the sandbox no longer exists, so a
sandbox made meanwhile keeps the state its command writes.

### 6. Detection of orphan volumes by name

`driver_volumes_rm_orphans` is a driver hook, and the core still refers to no tool.
It gets the sandboxes to keep on stdin.
That set has the sandboxes of the list and the sandboxes that still have a state file.
A sandbox whose sync lock a command holds belongs to the set too,
because a sandbox in the making has its volumes before it's listed or has a state file.
The Docker plugin removes each volume whose name starts with `<sandbox>-` for a `<sandbox>` not in that set.
A label would say whose a volume is, but the volumes that exist now have none.

### 7. A failure keeps the state

A delete that fails warns with `openshell sandbox delete <name>`,
keeps the state file and makes `oshbx prune` exit with status 1. prune tries a volume still in use for up to 30 seconds
and then names `docker volume rm` as the way to remove it.

## Risks / trade-offs

- [A volume of another tool has a name in the oshbx pattern] → Its name must match `osb-<project>-<8 hex digits>`,
  the first eight of the SHA-1 of a repository path.
  Label volumes if oshbx ever shares a Docker with a tool that uses such names.
- [Something kills prune after it starts a sandbox and before it deletes it] → The sandbox keeps its work,
  and `oshbx halt` stops the sandbox at the next boot.
- [Prune was never run against the real gateway] → The tests drive mocks.
  Run it once by hand on a machine where losing a sandbox is fine.
- [`openshell sandbox delete` on a driver other than Docker] → Nobody has verified that.
  Deleting is the same in oshbx for every driver.
  The volumes alone are Docker's.
