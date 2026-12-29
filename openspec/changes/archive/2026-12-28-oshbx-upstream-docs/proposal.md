# Proposal

## Why

The docs of oshbx used to say what OpenShell does in their own words, or to stop before the step that OpenShell takes.
The page on install gave no versions of Docker and Podman and no kernel, where OpenShell requires both.
The rows of the troubleshooting on `gateway.toml` told a user to edit it,
and stopped before the file is checked or the gateway restarted.
No row said what to do when OpenShell blocks a host, which it answers with a drafted rule in every sandbox.

A copy of the documentation of OpenShell drifts.
Upstream moves a page or a number, and the docs of oshbx keep the old one.

## What Changes

- **A page links the documentation of OpenShell for what OpenShell does.**
  A new requirement of `documentation` says it.
  A page says only what oshbx does with it, in a short lead-in before the link.
- **`install.md` links the support matrix of OpenShell** for the releases it supports.
  It also links it for the versions of Docker and Podman and the kernel that the host needs.
- **`troubleshooting.md` links upstream where a row stopped too early.**
  The rows on `gateway.toml` link the installation guides, which say how to check the file and to restart the gateway.
  The rows on a gateway that doesn't answer link the page of the gateway, which gives the commands that check it.
- **`troubleshooting.md` gets a row for a blocked host.**
  It links the guide of upstream to review and to approve the drafted rule, and the page of the policy advisor.
  A host that the agent needs every time goes in the network rules of a plugin.
- **`writing-a-plugin.md` and the skill of a plugin say to keep `stable_placeholder: true`** on each credential of a
  profile.
  `oshbx setup` replaces a key while agents run, and the setting is what upstream reserves for that.
- **`bases/alpine/policy.yaml` says why oshbx doesn't open `/sys/fs/cgroup`,**
  where the default policy of OpenShell opens it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `documentation`: gains `The docs link OpenShell for what OpenShell does`.

## Impact

- **Behavior:** none changes. oshbx runs the same commands and assembles the same policy.
  The comment in `policy.yaml` doesn't change a line of it.
- **Tests:** none.
  The tests never read a page of the docs.
- **Files:** `docs/src/install.md`, `docs/src/troubleshooting.md`, `docs/src/writing-a-plugin.md`,
  `skills/oshbx-plugin/SKILL.md` and `bases/alpine/policy.yaml`.
- **Decisions:** `design.md` records each choice that a read of the documentation of upstream left open.
