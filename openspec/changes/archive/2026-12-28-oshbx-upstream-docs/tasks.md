# Tasks

The tests never read a page of the docs.
This change leaves `tests/` as it is.
Each task ends with what a reviewer reads.
The text of each task is under `The text` below.

## 1. The pages

- [x] 1.1 In `docs/src/install.md`, add a line to the bullet of OpenShell and one to the bullet of Docker or Podman.
      Run `rumdl fmt docs/src/install.md`.
      Verify that each bullet links the support matrix of OpenShell, and that the page has no version of OpenShell,
      Docker or Podman.
- [x] 1.2 In `docs/src/troubleshooting.md`, extend the rows of `the OpenShell gateway does not answer`,
      of `the gateway runs <driver>`, of `NOTE: <plugin> mounts a volume` and of `ERROR: cannot read sandbox <name>`,
      and add the row of a blocked host at the end of `The session and its pull`.
      Run `rumdl fmt docs/src/troubleshooting.md`.
      Verify that each of the five rows links a page of OpenShell.
      Also verify that no row says how to restart the gateway or which command checks it.
- [x] 1.3 In `docs/src/writing-a-plugin.md` and in `skills/oshbx-plugin/SKILL.md`, extend the row of `profile.yaml`.
      Run `rumdl fmt docs/src/writing-a-plugin.md skills/oshbx-plugin/SKILL.md`.
      Verify that the two rows say to keep `stable_placeholder: true` on each credential,
      and that neither explains the placeholder beyond that.

## 2. The policy of the base

- [x] 2.1 In `bases/alpine/policy.yaml`, add the two comment lines under the first one.
      Verify that `git diff bases/alpine/policy.yaml` has comment lines alone.

## 3. The whole

- [x] 3.1 Run `hk check --all`, `make test` and `openspec validate oshbx-upstream-docs --strict`.
      Verify that each passes.
- [x] 3.2 Open each link that this change adds.
      Verify that each opens a page of the documentation of OpenShell that gives what its lead-in says.

## The text

`docs/src/install.md`, in the bullet of OpenShell, after the line on the installation guides:

```markdown
  Its [support matrix](https://docs.nvidia.com/openshell/latest/about/support-matrix) says which releases it supports.
```

`docs/src/install.md`, in the bullet of Docker or Podman, after the line on the gateway configuration file:

```markdown
  The [support matrix of OpenShell](https://docs.nvidia.com/openshell/latest/about/support-matrix) gives the versions of
  Docker and Podman, and the kernel that the host needs.
```

`docs/src/troubleshooting.md`, at the end of the row of `the OpenShell gateway does not answer`
and of the row of `ERROR: cannot read sandbox <name>`:

```markdown
The [page of OpenShell on the gateway](https://docs.nvidia.com/openshell/latest/how-it-works/gateways/overview) gives the commands that check it.
```

`docs/src/troubleshooting.md`, at the end of the row of `the gateway runs <driver>`
and of the row of `NOTE: <plugin> mounts a volume`:

```markdown
The [installation guides of OpenShell](https://docs.nvidia.com/openshell/latest/about/installation) say how to check the file and to restart the gateway.
```

`docs/src/troubleshooting.md`, the new row at the end of `The session and its pull`:

```markdown
| The agent says that a host is blocked | OpenShell drafts a rule from each blocked connection. The [guide to a first agent of OpenShell](https://docs.nvidia.com/openshell/latest/about/run-your-first-agent) shows how to review the rule and to approve it. A host that the agent needs every time goes in [the network rules of a plugin](writing-a-plugin.md#network-rules). The [policy advisor of OpenShell](https://docs.nvidia.com/openshell/latest/how-it-works/policies/advisor) lets the agent propose a rule itself. |
```

`docs/src/writing-a-plugin.md`, the row of `profile.yaml`:

```markdown
| `profile.yaml` | A provider profile of OpenShell, which `oshbx setup` reads with the profiles of the folder. Keep `stable_placeholder: true` on each credential: a key that `oshbx setup` replaces then comes to the agents that run |
```

`skills/oshbx-plugin/SKILL.md`, the row of `profile.yaml`:

```markdown
| `profile.yaml` | A provider profile of OpenShell, with an `id:` and its variables under `env_vars:`, which `oshbx setup` reads. Keep `stable_placeholder: true` on each credential |
```

`bases/alpine/policy.yaml`, under the first line:

```yaml
# /sys/fs/cgroup stays closed, though the default policy of OpenShell opens it:
# oshbx sets no container limits, so nothing in the sandbox has a limit to read there.
```

## Workflow follow-up

- Archive the change once the tasks are complete.
- The links go to `latest`, and their paths are the ones of v0.1.14.
  When OpenShell releases a new minor, open the four pages to check that each path still exists.
