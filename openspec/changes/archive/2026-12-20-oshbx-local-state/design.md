# Design

## Context

The proposal says why the state of the agents leaves the volumes.
These are the facts the decisions stand on.

- **What exists.**
  `oshbx_persist DIR SUFFIX` mounts the volume `<sandbox>-SUFFIX` at DIR.
  The checkout of the project and every extra checkout are volumes too.
  Between them, the bundled harnesses persist four directories.
  A driver plugin makes the volumes before the sandbox exists,
  and `create_sandbox` passes them to OpenShell as the configuration of the compute driver, in `--driver-config-json`.
- **What the gateway does with it.**
  Every compute driver refuses the configuration of a driver from a caller
  until `allow_driver_config = true` is in the configuration of the gateway.
  With resource admission on, which is its default, a caller gets volumes with a label, `tmpfs` and GPUs.
  The gateway still refuses a path of the host.
  The switch is the decision of the one who runs the gateway.
  On a gateway that one person uses, the caller is oshbx, which runs as that person already.
  The agent in the sandbox gains nothing from the switch. oshbx can't read it,
  since `gateway_driver` reads the compute drivers alone.
  The first command that creates a sandbox is then the first to fail.
- **The driverless mode.**
  With `from=` or `template=`, oshbx runs without a driver plugin
  and leaves the configuration of the driver out of the call.
  A sandbox keeps the state of its agents until oshbx replaces it.
- **What moves files today.**
  The push and the pull move the tree with `openshell sandbox upload` and `openshell sandbox download`,
  on every compute driver, through `up` and `down`.
  A download of a directory puts its files into the destination.
  An upload of a directory puts it under its own name in the destination,
  and `--no-git-ignore` sends the files that a `.gitignore` names.
- **The state home.**
  `${XDG_STATE_HOME:-$HOME/.local/state}/oshbx-sync/` has `<sandbox>.env`,
  its locks and the state of the extra checkouts.
  `forget_state` removes the files named `<sandbox>.*` and calls the hooks of the driver for volumes.
- **When a pull runs.**
  `pull()` starts the sandbox, and returns early when there is nothing to pull.
  `finish()` calls `pull_all` when the last session ends, `push()` calls `pull` before it uploads,
  and `reconcile` calls it before a replacement.
- **The code that assumes a mount.**
  `synced_mounts`, `compute_driver_mounts_json`, `compute_driver_volumes_prepare`,
  `create_sandbox` and `unmounted_synced`, the mounts without write access of the policy,
  and the check of `oshbx_mount` in `preflight`.
  `compute_marker` hashes the fragment of `compute_driver_marker_fragment`, the policy and the profiles.
- **The tree.**
  It contains the work of `oshbx-volumes-optional`, which isn't archived: an off mode for the volumes,
  with its tests and its docs.
  The tasks of this change rework that work.

## Goals / Non-Goals

**Goals:**

- The state of an agent is still there after oshbx replaces its sandbox, on every compute driver.
  A driver plugin isn't needed, and the gateway keeps its default configuration.
- The default of oshbx runs against the default of OpenShell.
- One path for the tree and the state: `sandbox upload` and `sandbox download`.
- The user sees what oshbx saved, and removes it with one command.

**Non-Goals:**

- A check of `allow_driver_config` in `oshbx setup` or `oshbx diagnose`.
  The gateway has nothing for it to read.
- A limit on the size of a copy, or a bound on the time of a save.
- An incremental copy.
- A save in the middle of a session.

## Decisions

### 1. The state moves by copy

Each pull downloads every persisted directory from the sandbox into the state home.
Before the first session starts in a sandbox that oshbx created, the copy goes back up.

The other ways are listed below.

- **The volumes as they are.**
  A driver plugin that manages volumes has to be on, with the daemon of Docker or Podman on the host.
  The switch in the gateway has to be on too.
  The driver for VMs refuses `type: volume`.
- **Storage next to the sandbox, through the driver.**
  Each driver would need a command of its own.
  Templates don't store state.
  `persist_workspace` belongs to Docker alone, and its storage goes when the sandbox goes.

### 2. The pull is the one place that saves

The save is the last step of `pull()`, after the sandbox started.
The result of the pull of the tree is kept: the save runs when that pull failed too.

The save is skipped before a push: `push()` sets `NO_STATE_SAVE` around the pull it runs first.
While another session uses the sandbox, `others_run` tells `pull()` to skip the save.
The pull of an extra checkout skips it too.

`oshbx stop` pulls before it stops, so it doesn't need a hook of its own.

**Alternative:** a save at the end of every session.
The first session to end would copy a state that another session is still writing.

### 3. One directory per sandbox

The copy of DIR is at `<state home>/<sandbox>.state/<DIR>`.
`forget_state` keeps it, since it removes files alone, and `oshbx prune --state` removes it.

**Alternative:** a directory for each path of a repository.
The name of the sandbox already has the hash of the path.

### 4. Saved state is data

The download goes to `<DIR>.new`, beside the last copy. oshbx counts the links,
removes every entry that is neither a file nor a directory, and sets the modes of the rest under `umask 077`.
It moves the last copy aside and renames the new one into its place.
Then it removes the old one.

A link goes because an upload keeps a link as it is, and the agent chose where it points.
The modes are set because the logins of the agents are in the copy, under the home directory of the user.

### 5. A pull never replaces a copy with nothing

Before the download, one call into the sandbox tells of each declared directory whether it's a directory,
a link or gone.
It also tells how many files it contains.
A link, a missing directory or an empty one keeps the copy.
The message names `oshbx rebuild <dir>` as the way to get the copy into the sandbox again.
A directory that oshbx never saved stays as it is, since there is nothing to keep.

### 6. A failed restore removes the sandbox, and a failed save keeps the last copy

The restore runs when `create_sandbox` returns.
It makes the parent of DIR and uploads the copy with `--no-git-ignore`.
Then it counts the files in the sandbox against the files of the copy.
When an upload fails or the counts differ, `create_cut` removes the sandbox and oshbx stops with status 1.
The next run creates the sandbox again and restores again.

`create_sandbox` leaves a sandbox that it couldn't finish.
A session in a sandbox without its state would save that empty state over the good copy at its end.

The save has no count of its own.
A daemon that writes into the directory of its state would fail that count at every pull.

### 7. The checkouts are plain directories

`has-checkout` answers `no` for a link, and for anything that isn't a directory.
`prepare` removes a link at the path before it runs `git init`.
Before a push, oshbx makes each declared directory that the sandbox lacks, empty.
The mounts without write access that the policy gave the checkouts are gone with their volumes.

### 8. The configuration of the driver is for the mounts

`compute_driver_create_args` prints nothing when `OSHBX_MOUNTS` is empty.
`compute_driver_volumes_prepare` makes the volumes that a plugin mounts alone.
What goes with the persisted volumes:

- the container that changes the owner of a volume,
  and `compute_driver_image_user` with its check that `USER` is a number;
- `driver_volumes_rm_synced`, `driver_volumes_rm_orphans` and `driver_volumes_leftover`;
- the wait of 30 seconds for a volume to come free.

The marker keeps the hash of the mounts, so a plugin turned on that mounts a volume still replaces the sandbox.

A refused creation prints the remedy, whatever OpenShell said.
The remedy has two parts.
The user allows the configuration of the driver in the gateway, or turns off the plugin that mounts.

**Alternative:** print the remedy when the error names `allow_driver_config`.
It breaks when OpenShell rewords the error.

### 9. `oshbx_persist DIR`

The suffix was the name of a volume, and each harness of the repository gave it its own.
The bundled harnesses call `oshbx_persist` with the directory alone.
A second argument stops oshbx, which prints the form `oshbx_persist DIR`.

### 10. `oshbx prune --state` takes the place of `--volumes`

oshbx doesn't make a volume of a sandbox any more, so `--volumes` wouldn't remove any.
`PRUNE_VOLUMES` goes with it, and the volume part of `prune` and of `discard` goes too.
The usage of `oshbx` and the three completion scripts offer `--state`.

### 11. The tests

- **In `tests/`, against the mocks.**
  The mock of `openshell` gets `MOCK_DOWNLOAD_FAIL` and `MOCK_UPLOAD_FAIL`.
  Its `cp -R` keeps links and FIFOs, so a case can plant them in the sandbox.
  The mocks of Docker and Podman write each call to `volume` to the log, which the cases compare.
- **In `integration/`, against the gateway.**
  The cases there plant a link, a FIFO and an executable in a persisted directory, run `stop` then a session, `rebuild`,
  and `prune --state`.

### 12. The documentation

- `README.md`: `allow_driver_config = true` leaves the requirement on Docker or Podman.
  One sentence says that a plugin which mounts a volume needs it, with a link to the page that explains it.
- `docs/src/security.md`: the diagram shows the copy of the state on the machine.
  The page says that the agent's state is as untrusted as anything the agent prints.
  It says that logins are plain files there, and that what the agent reads can leave with its state.
- `docs/src/writing-a-plugin.md` gives `oshbx_persist DIR`.
  It says which volumes a hook finds, and it lists the hooks that went.
- The pages of `docker`, `podman` and `docker-mcp`.
  The first two manage the volumes a plugin mounts.
  One says that a copy of the downloads can leave in the saved state, the one on `docker-mcp`.
- The pages and the READMEs of `claude`, `codex` and `opencode`: where the state of the harness is saved.
- `docs/src/configuration.md`, `install.md`, `uninstall.md`, `commands.md` and `troubleshooting.md`:
  the section on volumes becomes one on the saved state, and `prune --volumes` becomes `prune --state`.

## Risks / Trade-offs

- **[Each pull copies the whole state]** → oshbx doesn't copy incrementally.
  The copy takes about two seconds for 250 MB on one machine.
  Both functions, the save and the restore, are the only places that know how the state moves.
  Another mechanism can replace the copy behind them.
- **[The state is durable at pulls alone]** → A machine that stops between two pulls loses what the agents wrote since.
  That is the trade of the tree too, and the page on sessions says so.
- **[A daemon may write into its directory of state during a download]** → The copy may contain a file half written.
  oshbx doesn't compare counts on a save, since that daemon would fail the comparison at every pull.
- **[The copy contains the logins of the agents in plain files]** → Each file gets the mode `0600`
  and each directory `0700`.
  The page on security says it, and `oshbx prune --state` removes the copy.
- **[A stopped sandbox keeps its workspace, by the documentation of OpenShell]** → The saves happen at pulls alone.
  A case in `integration/` stops a sandbox and starts it again.
  It checks that the login of the agent is still there.
- **[A driver plugin of the user has hooks of its own]** → One may assume
  that `driver_volumes_prepare` made the persisted volumes.
  `docs/src/writing-a-plugin.md` says which volumes a hook finds.
- **[The agent can delete or move its copy of the tree]** → The next pull reports the checkout as gone.
  Those edits are lost.
  The page on sessions says so.
- **[The gateway can be on another machine]** → The state crosses the network at each pull, as the tree does.
- **[The mock of `openshell` may differ from the command on a link, a socket or a mode]** → The cases in `integration/`
  plant them.
- **[The marker changes for every sandbox]** → Each one is replaced at its next start, after its pull.
- **[`oshbx-openshelld-ci` asserts mounts that stay]** → Its cases in `integration/` describe the volumes of before.
  This change rewrites them in task 6.1.
