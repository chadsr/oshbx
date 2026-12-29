# Proposal

## Why

After a reboot, `oshbx` can't open a sandbox that exists.
OpenShell keeps a directory per sandbox under the runtime directory of the user, `$XDG_RUNTIME_DIR/os-s/s/<id>`,
and mounts it into the sandbox at `/.openshell/channel/control`.
It makes the directory when the sandbox is created, and not at a start.
A reboot removes it, and the start fails in the stage of the bundle:
`Docker responded with status code 404: Could not find the file / in container …`. oshbx keeps the sandbox, as it must.
It gives `oshbx pull` as the way out, which starts the sandbox too and fails the same way.
The other way out is `oshbx discard`, which drops the work.
A sandbox that was fine before the reboot is lost or stuck after it.

Making the directory by hand makes the sandbox start again.
This was checked with OpenShell 0.1.14 and Docker 29.10.2: the gateway fills the directory at the start.

## What Changes

- **oshbx makes the runtime directory of a sandbox before it starts the sandbox.**
  When OpenShell keeps its runtime state under `$XDG_RUNTIME_DIR/os-s` and the directory of the sandbox is missing,
  oshbx makes it.
  The directory gets the access rights the gateway gives it.
  Without that root, oshbx makes nothing.
- **The message of a sandbox that doesn't start gives the ways out that work.**
  `oshbx pull` can't run until the sandbox starts.
  The message doesn't give it then.
  Instead it says that the sandbox doesn't start and that its work can't be read,
  and gives `oshbx diagnose` and `oshbx discard`.
- **Docs.**
  The row of a sandbox that doesn't start on the page of troubleshooting says that oshbx makes the directory itself.
  It also says what to do when OpenShell still can't start the sandbox.

The change doesn't break anything.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sandbox-lifecycle`: a new requirement, "The runtime directory of a sandbox," and a new requirement,
  "The ways out when the sandbox doesn't start."

## Impact

- Code: `start_sandbox()` in `lib/oshbx/lifecycle.sh`, which every command that starts a sandbox goes through,
  and the message of `recreate_sandbox()` there.
- Tests: `tests/sandbox-lifecycle.bats`, and the mock of OpenShell in `tests/bin/openshell`.
  The mock prints the id of a sandbox and fails a start like the real one does when the directory is missing.
- Docs: `docs/src/troubleshooting.md`.
- Not in this change: a command that copies the work out of a sandbox that doesn't start,
  and a check of `oshbx diagnose` on the directory.
- Order: `oshbx-sync-work` changes "Not replaced with unsynced work."
  This change leaves that requirement alone, and the two archive in any order.
