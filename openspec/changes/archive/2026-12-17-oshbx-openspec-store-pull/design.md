# Design

## Context

See proposal.md for the reason of a pull from the directory of a checkout.
The change builds on:

- **Extra checkouts are a mechanism of the core.**
  `pull_all` in `lib/oshbx/sync.sh` pulls the project,
  then the state files `<sandbox>.<plugin>-<id>.env` of that sandbox, each through `in_checkout`,
  which takes the lock `<plugin>-<id>.lock`: one sync per checkout, whatever the sandbox.
  The `checkouts` hooks run in `push`, in `rebuild` and in a session alone.
- **The name of a sandbox comes from the path of its repository**, `<name of the directory>-<hash of the top level>`.
  A checkout that other sandboxes sync has no sandbox with that name.
- **Each command takes the sync lock of its sandbox, `<sandbox>.sync.lock`, on descriptor 7, for its whole run**,
  and a session releases it while the agent runs.
  `oshbx pull` stops its sandbox at exit, from its EXIT trap, when no session runs on it.
- **`pull` reads its sandbox through `SANDBOX_NAME`, `TARGET`, `STATE`, `CONFLICTS` and `TOP`**,
  which it uses in its messages, and starts the sandbox when it isn't Ready.
- **`openspec store register [path] --id <id> --yes`**
  (openspec 2.4.1, the version the layer pins)
  takes the id from the metadata of the store, `.openspec-store/store.yaml`, or else from the name of its folder.
  Without metadata it needs a confirmation, and fails where there is no terminal.
- **`oshbx-macos` is in progress** and edits other parts of `oshbx` and of `lib/oshbx/sync.sh`.

The requirements are in `specs/`, which this document doesn't restate.

## Goals / Non-Goals

**Goals:**

- `oshbx pull` in the directory of a checkout brings back its edits from the sandboxes that sync it.
  It pulls the checkout alone, and doesn't pull a project checkout of those sandboxes.
- A command run in the directory of a checkout doesn't change the state of a sandbox that runs.
- OpenSpec stays in its plugin.
  The pull is about extra checkouts of any plugin, and the plugin changes in its own directory alone.

**Non-Goals:**

- `push`, `stop`, `rebuild` and `discard` in that directory acting on the sandboxes that sync it.
- Pulling the projects of those sandboxes from there.
- A line that sums up the sandboxes that had nothing to pull.

## Decisions

### 1. The pull is in the core, and OpenSpec stays in its plugin

`lib/oshbx/sync.sh` gains two functions, which find the sandboxes and pull from them.
The entry point calls them for `pull` alone.
The openspec plugin changes in `plugins/openspec/plugin.sh` only (decision 9).
*Alternative: a hook of the plugin that runs in `pull`.*
It would give each plugin a hand in a command of the core, where the core pulls extra checkouts already.
With the plugin off, the state files of extra checkouts don't exist, and the functions do nothing.

### 2. The sandboxes are found by their state files

A state file `<sandbox>.<plugin>-<id>.env` whose `dir=` is the directory belongs to a sandbox that syncs it.
The state file of the checkout of a project never matches, because its name has no second dot.
On top of that, a regular expression on the name checks it, as `prune` does.
`pull` doesn't run the `checkouts` hooks, as the specification of `extra-checkouts` says,
and the host doesn't need a tool.

### 3. Each sandbox is pulled in a subshell, before the pull of the directory's own sandbox

The sync lock is one descriptor.
The pull of a sandbox takes the lock of that sandbox by opening the descriptor anew,
and the pull of the directory's own sandbox then takes its own again, as today.
The EXIT trap, which stops the sandbox of the directory when no session runs on it,
reads the name of that sandbox alone.
Since a subshell keeps its changes to itself, the name, the state file, the conflicts file,
the target and `TOP` come back as they were.
The entry point calls `work_dir` before the loop, as `pull_all` does,
because a subshell that creates its own scratch directory leaves it behind.
It reads the state files into an array before the loop, so that a pull doesn't read the list from its input.
It sets the EXIT trap after it has taken the lock of the directory's own sandbox, as today.
*Alternative: the EXIT trap before the sync lock.*
The trap would stop the sandbox at exit when the pull gives up on a lock that another command has held for a minute.
That sandbox may be in use then by the last pull of a session, which runs without a session lock.
*Alternative: the sandboxes that sync the directory after its own pull.*
The trap would then run with the name of the last of them and stop it.
The lock of the directory's own sandbox would be gone by then too.

### 4. Each sandbox is left as it was found

The pull reads the phase of the sandbox once, before it pulls.
After the pull it calls `stop_sandbox` only when it read the phase and the phase was one other than Ready.
`sandbox_info` returns 2 for a sandbox that is gone and 1 for one that can't be read, and the pull stops neither.
A command run in the directory of a store has no hand in the life of the sandbox of another repository.
A sandbox with a session runs, and the pull doesn't stop one that runs, so a session isn't disturbed.
A sandbox that was stopped doesn't stay up, one per repository, until `oshbx halt`.
*Alternative: stop each sandbox without a session, as `oshbx pull` does for a project.*
That reaches into a sandbox that belongs to another directory.
*Alternative: never stop one.*
The pull has to start a stopped sandbox to read it,
so ten repositories that sync one store would leave ten sandboxes up.

### 5. A pull that fails for one sandbox doesn't keep the others from being pulled

When another command has held the sync lock of a sandbox for a minute,
the pull says so for that sandbox and goes on to the next.
The status is 1 when one of them failed.
*Alternative: `die`, as the entry point does for the lock of the directory's own sandbox.*
One busy sandbox would keep the edits of the other ones away.

### 6. The messages give the project of the sandbox

`TOP` is the project of the sandbox, read from its own state file, while that sandbox is pulled.
The messages of `pull` give that project, so `oshbx discard <project>` in one of them is a command that works.
`oshbx pull --force <directory>` works as well, since each pull reads `FORCE`.
Failures from code outside `pull` have messages without the project:

- `checkout_target`, when the `target=` line is missing.
- `in_checkout`, when another oshbx session syncs the checkout.
- The sync lock of the sandbox, when another command has held it for a minute: `sync_lock` is silent then.

`pull_holder` prints one line on every failure, after the message of that failure.
The line starts with `ERROR: the checkout was not pulled from <sandbox>, the sandbox of <project>`.
Then comes `Run 'oshbx pull <project>' there, or 'oshbx discard <project>' to forget that sandbox`.
*Alternative: a requirement for the failures inside `pull` alone.*
An error about one sandbox of ten would leave the user to find its project.

### 7. Without a state file of its own, the directory isn't pulled from a sandbox of its own

With a sandbox that syncs the directory, `pull_all` doesn't run for a directory without a state file.
Its line about a missing state file would otherwise come first and read as a failure ahead of a pull that works,
and the run would leave a lock file behind for a sandbox that doesn't exist.
Without a sandbox that syncs the directory, the line stays, or the error about a sandbox without a state file.
*Alternative: always run it.* That line comes first.

### 8. `push`, `stop`, `rebuild` and `discard` in that directory don't change

They answer for a sandbox of the directory's own, as in any repository.
*Alternative: `discard` that forgets the checkout in the sandboxes that sync the directory.*
It would have to save the tree of each under a ref in the checkout before it forgets the state files.

### 9. `openspec store register` gets `--id` and `--yes`

In the sandbox the store is at `/sandbox/openspec-store-<id>`.
Without metadata, the command would register the store under the name of its folder, `openspec-store-team`.
`--yes` is for the sandbox, which has no terminal.
For a store without `.openspec-store/store.yaml` the command needs a confirmation, and fails.
A store that the host declares always has that file,
since `openspec store register` writes it and `openspec context` refuses a store without it.
The sandbox lacks the file when the store ignores `.openspec-store/` on the host,
because the push stages tracked and non-ignored files alone.
`--yes` writes that file, untracked, into the checkout in the sandbox.
The pull brings the file back as any file the sandbox adds, and drops it when it's ignored here.
This was checked with openspec 2.4.1.
With metadata, a store registers the same with both flags.
A second registration leaves the registry as it is and exits with 0.
An `--id` that differs from the metadata is refused, which can't come up, since the host reports the id of the metadata.
*Alternative: the registry of the host copied into the sandbox.*
It has the stores of other repositories in it, at paths of the host.

## Risks / Trade-offs

- [The pull starts a stopped sandbox] → It needs the gateway and the driver up, as `oshbx pull` of a project does,
  and it stops the sandbox again when the pull is over, also when the pull failed.
- [A signal during the loop] → The subshell ends and its lock with it.
  A sandbox it started stays up until `oshbx halt`.
  The state file is as it was, so the work isn't lost, and the next pull offers it.
- [A state file with an empty `base_tree`] → Without a push into it, a sandbox can't hold work that isn't on the host,
  and `gone` and `discard` leave such a file behind with its `dir=`, so `checkout_holders` lists it.
  `pull_holder` returns 0 before it takes a lock, without a message.
  `oshbx prune` forgets the file with a sandbox that is gone.
- [Edits to the same lines of the checkout from two sandboxes] → The second pull merges its edits onto a tree
  that already has the first ones.
  The conflict goes into the index of the checkout as for any pull, and the message gives the sandbox.
- [`oshbx-macos` edits `oshbx` and `lib/oshbx/sync.sh` too] → The entry point changes in the `pull` branch of the case
  over the commands, and the library gains two functions after `pull_all`.
  They are merged by hand where both land.
