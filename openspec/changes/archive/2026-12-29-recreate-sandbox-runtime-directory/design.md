# Design

## Context

See proposal.md for why.
What sets the approach:

- **Every start goes through one function.**
  `reconcile()`, `pull`, `discard` and the sync before a session call `start_sandbox()` in `lib/oshbx/lifecycle.sh`.
  Every command goes through it.
- **`start_sandbox()` already reads the output of `openshell sandbox get`.**
  It takes the phase from the `Phase:` line.
  The output has an `Id:` line too, with the id of the directory.
- **The gateway makes the directory with mode 0711, owned by the user, and fills it at the start.**
  Checked by hand: an empty directory was enough, and the gateway made `supervisor/` in it at the start.
- **The gateway makes `$XDG_RUNTIME_DIR/os-s` at its start, before any sandbox exists.**
  Its presence says that OpenShell keeps its runtime state there.
- **The unit tests mock OpenShell** (`tests/bin/openshell`) and never run a driver or a gateway.
  Today the mock omits the `Id:` line, and its start doesn't fail on a directory.
  `integration/gateway/` runs the real CLI, the real driver and a gateway.
- **`oshbx-sync-work` modifies "Not replaced with unsynced work."**
  A MODIFIED block here too would overwrite its text at the second archive.
- **The cause is in OpenShell.** oshbx works around it until OpenShell makes the directory at a start.

## Goals / Non-Goals

**Goals:**

- A sandbox that exists starts after a reboot, with its work.
- A setup where OpenShell doesn't keep runtime state under `$XDG_RUNTIME_DIR` stays as it is.
- A user whose sandbox doesn't start for another reason gets ways out that work.

**Non-Goals:**

- Copying the work out of a sandbox that doesn't start.
- A check of `oshbx diagnose` on the directory.
- Any change to `pull`, `discard` or `prune` beyond what the start gives them.

## Decisions

### 1. Make the directory before the start, in `start_sandbox()`

A function `sandbox_runtime_dir` takes the output of `sandbox get` and runs right before `osx sandbox start`.
It returns when `$XDG_RUNTIME_DIR/os-s` doesn't exist, takes the id from the `Id:` line,
and runs `mkdir -p -m 0711 -- "$rt/s" "$rt/s/$id"`.
An error of `mkdir` is ignored: the start then fails as before, and the message of decision 3 shows the way.

Before the start, not after a failure: a retry would parse the text of an error of Docker,
and that text changes with Docker.
Before the start costs one `mkdir` that does nothing when the directory exists.
The id must match a UUID before it goes into a path, because the output of OpenShell is input at a trust boundary.
`mkdir -p` keeps a directory that exists with its files: the gateway fills it at the start.

Alternative, a hook of the compute driver such as `docker_sandbox_start`: the directory belongs to the gateway,
not to Docker.
Podman gets the same mount.
The hooks of `lib/oshbx/compute_driver.sh` are for images and volumes,
and `start_sandbox()` already knows the ways of OpenShell, such as the stop before a start from phase Error.

The code has a `TODO` comment with the version of OpenShell that needs it.

### 2. The mock of OpenShell prints the id and fails like the real one

`sandbox create` writes the id of the sandbox next to its other markers,
and `sandbox get` prints `Id: <id>` after `Name:`.
The mock makes `$XDG_RUNTIME_DIR/os-s/s/<id>` at the create when `$XDG_RUNTIME_DIR/os-s` exists, as the gateway does.
With `MOCK_SANDBOX_RUNTIME_DIR=1`, `sandbox start` fails with the message of the real one when
that directory doesn't exist.
The tests that need it set `XDG_RUNTIME_DIR` under their temporary folder, as they set `HOME`.
The other tests run as before.

### 3. The message of a sandbox that doesn't start, in `recreate_sandbox()`

`recreate_sandbox` gets the reason as its first argument, and `reconcile` passes `sandbox does not start`.
On that reason, with work that wasn't pulled or that oshbx can't read, the message is:

```text
ERROR: <name> does not start: its work can't be read and nothing was deleted.
       Run 'oshbx diagnose' for why it doesn't start, or 'oshbx discard <dir>' to drop its work
```

The other reasons keep the message with the two ways out, because the sandbox runs then and `oshbx pull` works.
The requirement is ADDED and not MODIFIED, for the reason in Context.
The message of "Not replaced with unsynced work" keeps its text for a sandbox that runs.

### 4. One row on the page of troubleshooting

The row of `ERROR: sandbox <name> does not start` in `docs/src/troubleshooting.md` says
that oshbx makes the directory of OpenShell for the sandbox at each start.
It also says that a sandbox that still doesn't start needs `oshbx diagnose`.
The skills of `skills/` get read against the change and don't need an edit: no command of the user changes.

## Risks / Trade-offs

- [OpenShell changes the path or the `Id:` line] → The id must be a UUID and the root must exist,
  or oshbx makes nothing.
  The message of decision 3 shows the way, and the bug comes back without a wrong directory.
- [The mock passes while the real gateway needs more than an empty directory] → Checked by hand before this change.
  The integration test of the tasks runs on a real gateway.
- [`XDG_RUNTIME_DIR` is unset] → oshbx makes nothing.
  The gateway has no runtime directory then either.
- [The message of decision 3 hides `oshbx pull` from a user whose sandbox starts later] → `oshbx pull` works at the next
  start.
  The message says why it can't run now.
