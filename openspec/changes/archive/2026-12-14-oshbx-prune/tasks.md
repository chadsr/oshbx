# Tasks

Each specification has a test file under `tests/`, named after it, and each of its scenarios is a test case.

## 1. The command

- [x] 1.1 Add `prune` to the command set of `oshbx` and to its usage and dispatch.
      `oshbx` accepts `--volumes` after `prune` alone.
      Add the command to the table of `README.md`, to those of `docs/reference.md` that take no directory,
      and to the values of `CMD`.
      Verify the scenarios of `command-interface` “Command set” and “Usage,”
      and of `configuration` “Commands without an agent.”
- [x] 1.2 Write `prune`, `prune_one` and `forget_gone` in `lib/oshbx/sync.sh`,
      and `holds_work` in `lib/oshbx/lifecycle.sh`.
      Describe `oshbx prune` in `docs/reference.md`, and use it in the uninstall steps of `README.md`.
      Verify the scenarios of `sandbox-lifecycle` “Prune” and “Prune forgets a sandbox that no longer exists,”
      and of `setup` “Leaving the sandboxes of other tools alone.”
- [x] 1.3 In `plugins/docker/plugin.sh`,
      retry the removal of the volumes of the checkouts and add `docker_driver_volumes_rm_orphans`.
      Describe the hook and the volumes oshbx removes in `docs/reference.md`.
      Verify the scenarios of `sandbox-volumes` “Waiting for a volume to come free”
      and “The volumes oshbx prune removes,” and that `hk check --all` passes.

## Workflow follow-up

- Archive the change once the review of the delta specs ends.
  That merges them into the main specifications.
