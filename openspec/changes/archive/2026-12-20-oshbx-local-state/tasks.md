# Tasks

Apply after `oshbx-openshelld-ci` and `oshbx-plugins-config-list`.
The first brings `integration/` and the job of CI, the second the line `plugins=` that its configuration uses.
The tree contains the work of `oshbx-volumes-optional`, which this change replaces.
Groups 1 to 3 rework it.
A case in `tests/` is in the file of its requirement and is named after the requirement and its scenario.

## 1. The declarations

- [x] 1.1 `oshbx_persist DIR` takes one argument.
  In `lib/oshbx/plugin.sh`, `oshbx_persist` and `persist_add` lose the suffix and the suffixes they reserve,
  and a second argument stops oshbx, which prints the form `oshbx_persist DIR`.
  `plugins/opencode/plugin.sh`, `plugins/claude/plugin.sh` and `plugins/codex/plugin.sh` give the directory alone.
  Cases in `tests/plugin-api.bats`: `Declarations` with `A suffix`,
  `A directory persisted twice` and `A name with a blank in it`.
  The cases of `The suffix of a synced directory is oshbx's own` go.
  The cases of `tests/bundled-harnesses.bats` on what each harness persists follow the spec.
  Verify: `bats --print-output-on-failure tests/plugin-api.bats tests/bundled-harnesses.bats`.
- [x] 1.2 `docs/src/writing-a-plugin.md` says `oshbx_persist DIR` in its table of the declarations and in its text.
  Verify: `vale docs/src/writing-a-plugin.md` doesn't report an error.

## 2. The setting of the old change goes

- [x] 2.1 `oshbx` and `lib/oshbx/` lose `volumes=`: the setting in `read_config`,
  its line in the message that lists the settings, and `volumes_on`.
  They also lose the two checks of `preflight` that it turned on or off.
  The check that a mount needs a driver plugin stays.
  `tests/configuration.bats` gets its list of the settings back, without `volumes`.
  Verify: `grep -rn 'volumes_on\|CFG_VOLUMES' oshbx lib` exits with status 1,
  and `bats tests/configuration.bats` passes.
- [x] 2.2 In the tests, the calls of `config_volumes_on` go, in `tests/test_helper.bash` and in the ten files that use them.
  The cases of `The volumes setting` in `tests/configuration.bats` go too,
  with the names `(Volumes are off)` and `(Volumes on)`.
  A case that says the state is lost changes sides: it becomes a case of group 3 or of group 4.
  The cases of `The checkout stays where it's` that the old change wrote stay.
  Verify: `grep -rn 'volumes' tests` has its matches in the cases on `oshbx_mount` alone,
  and `bats --print-output-on-failure tests` passes.
- [x] 2.3 The docs lose the setting: `README.md`, `docs/src/install.md`, `docs/src/uninstall.md`,
  `docs/src/configuration.md`, `docs/src/troubleshooting.md` and `docs/src/writing-a-plugin.md`.
  What stays is `allow_driver_config = true`, which a plugin that mounts a volume needs.
  Verify: `grep -rn 'volumes=' README.md docs plugins` exits with status 1,
  and `vale README.md docs/src plugins` doesn't report an error.

## 3. The state is saved on the machine

- [x] 3.1 `lib/oshbx/state.sh` has `state_save`, `state_restore` and `state_forget`, and `oshbx` sources it.
      A save downloads each declared directory into `<state home>/<sandbox>.state/<DIR>.new`.
      It counts the links.
      It removes every entry that is neither a file nor a directory.
      Then it sets the modes under `umask 077` and renames the copy into place.
      The part of `lib/oshbx/sandbox.sh` that runs in the sandbox answers, for each directory, whether it's a directory,
      a link or gone.
      It also answers how many files it contains.
      The mock in `tests/bin/openshell` gets `MOCK_DOWNLOAD_FAIL` and `MOCK_UPLOAD_FAIL`.
      Cases of `sandbox-volumes` in `tests/sandbox-volumes.bats`:
      `A persisted directory is saved on the machine` and `Saved state is data`.
      Also `A pull never replaces a copy with nothing` and `A failed save keeps the last copy`.
      Verify: that file passes, and `hk check oshbx lib tests` passes.
- [x] 3.2 `pull()` in `lib/oshbx/pull.sh` saves at its end, when it started the sandbox and no other session runs.
  `push()` in `lib/oshbx/sync.sh` sets `NO_STATE_SAVE` around the pull it runs first.
  The cases of `A pull saves the state` join `tests/sandbox-volumes.bats`.
  Verify:
  `bats --print-output-on-failure tests/sandbox-volumes.bats tests/push.bats tests/pull.bats tests/sessions.bats`.
- [x] 3.3 `create_sandbox` in `lib/oshbx/lifecycle.sh` restores the copies when it returns.
      It counts the files of the sandbox against the copy, and removes the sandbox through `create_cut` when that fails.
      The cases of `A failed restore removes the sandbox` join `tests/sandbox-volumes.bats`,
      and the case `The saved state is back` of `Creation` joins `tests/sandbox-lifecycle.bats`.
      Verify: `bats --print-output-on-failure tests/sandbox-volumes.bats tests/sandbox-lifecycle.bats`.
- [x] 3.4 The docs say where the state is saved, when, and how it's removed.
      `docs/src/configuration.md` gets a section on the saved state where its section on volumes was.
      `docs/src/security.md` shows the copy on the machine in its diagram.
      It says that the state is as untrusted as what the agent prints.
      It also says that logins are plain files there, and that what the agent reads can leave with its state.
      `docs/src/sync.md` says that a pull saves the state.
      The pages and the READMEs of `claude`, `codex` and `opencode` give the directory that oshbx saves.
      Verify: `vale docs/src plugins README.md` and `mdbook build docs` don't report an error.

## 4. The checkouts are plain directories, and the driver mounts for `oshbx_mount` alone

- [x] 4.1 The checkouts lose their volumes.
  `synced_mounts` in `lib/oshbx/sync.sh` lists the directories for the annotation `oshbx-sync`
  and doesn't persist a directory.
  `has-checkout` in `lib/oshbx/sandbox.sh` answers `no` for a link and for anything that isn't a directory,
  and `prepare` removes a link at the path before `git init`.
  A push makes each declared directory that the sandbox lacks, empty.
  `unmounted_synced` and its caller in `lib/oshbx/lifecycle.sh` go.
  The policy doesn't give the checkouts a mount without write access any more.
  Cases in `tests/sandbox-lifecycle.bats`: `The checkout stays where it's` with its six scenarios.
  `tests/extra-checkouts.bats` and `tests/sandbox-policy.bats` pass.
  Verify:
  `bats --print-output-on-failure tests/sandbox-lifecycle.bats tests/extra-checkouts.bats tests/sandbox-policy.bats`.
- [x] 4.2 The driver plugin works for `oshbx_mount` alone.
      In `lib/oshbx/compute_driver.sh`, `compute_driver_create_args` is empty when no plugin mounts a volume,
      `compute_driver_mounts_json` lists `OSHBX_MOUNTS` alone, and `compute_driver_volumes_prepare` makes those volumes.
      The container that changes the owner of a volume, `compute_driver_image_user`, `compute_driver_volumes_rm_synced`,
      `compute_driver_volumes_rm_orphans`, `compute_driver_volumes_leftover`,
      `compute_driver_volumes_rm` and the wait for a volume go.
      In `create_sandbox`, the lines after a refused creation say what to do.
      That is to allow the configuration of the driver in the gateway, or to turn off the plugin that mounts.
      Cases in `tests/sandbox-volumes.bats`:
      `Mounts go through the driver's configuration` with its three scenarios on the scripts.
      Also `A mounted volume`, `Creation of a missing volume`,
      `A changed set of volumes replaces the sandbox` and `An existing volume keeps its owner`.
      In `tests/bundled-plugins.bats`: `The Docker driver plugin` with `No plugin that mounts`,
      `The Podman driver plugin` with its two scenarios, and `The mount of docker-mcp`.
      In `tests/plugin-api.bats`: `A named compute driver` with its first two scenarios.
      `tests/sandbox-image.bats` loses `The user of the image`.
      Verify:
      `bats --print-output-on-failure tests/sandbox-volumes.bats tests/bundled-plugins.bats tests/plugin-api.bats tests/sandbox-image.bats`,
      and `hk check oshbx lib` passes.
- [x] 4.3 `docs/src/writing-a-plugin.md` says that a driver hook finds the volumes a plugin mounts alone,
  and it lists the hooks that went.
  The pages of `docker` and `podman`, with their READMEs, drop `/bin/chown` and the volumes that plugins persisted.
  The page of `docker-mcp` says that a copy of the downloads can leave the sandbox in the saved state.
  The lines of the table in `docs/src/plugins.md` follow.
  Verify: `vale docs/src plugins README.md` and `mdbook build docs` don't report an error.

## 5. `oshbx prune --state`

- [x] 5.1 `oshbx` takes `--state` after `prune` alone, and the usage says `oshbx prune [--state]`.
  In `lib/oshbx/sync.sh`, `prune` saves what the plugins persist before it deletes a sandbox,
  keeps `<sandbox>.state` unless `--state` is given, and a sandbox it deletes whose save fails stays.
  `forget_state` doesn't call a hook of the driver for volumes.
  `discard` saves before it forgets a sandbox, and keeps the copy when the sandbox is gone.
  `PRUNE_VOLUMES` and the volume part of `prune` and of `discard` go.
  Cases in `tests/sandbox-lifecycle.bats`: `Prune` with `The saved state` and `A save that fails`,
  `Prune forgets a sandbox that no longer exists`, `The saved state that prune removes` with its four scenarios,
  `Discard keeps a copy first` with `The saved state`, and `Discard of a sandbox that no longer exists`.
  Verify: `bats --print-output-on-failure tests/sandbox-lifecycle.bats`.
- [x] 5.2 `completions/oshbx.bash`, `completions/oshbx.zsh` and `completions/oshbx.fish` offer `--state` after `prune`,
  and `--volumes` nowhere.
  Cases in `tests/command-interface.bats`: `Usage` with `An option that is gone`.
  Cases in `tests/shell-completion.bats`: `The words offered` and `The completion scripts`.
  Verify: `bats --print-output-on-failure tests/command-interface.bats tests/shell-completion.bats`.
- [x] 5.3 `docs/src/commands.md` says `oshbx prune [--state]` and what the flag removes.
  The uninstall steps of `README.md` and `docs/src/uninstall.md` run `oshbx prune --state`,
  and their line that removes the volumes by the start of their names goes.
  The rows of `docs/src/troubleshooting.md` on stopped sandboxes and on an agent that logs in again follow.
  `README.md` keeps `allow_driver_config = true` apart from Docker or Podman, in one sentence.
  It says that a plugin which mounts a volume needs it, and it links to the page that explains it.
  Verify: `vale README.md docs/src` and `mdbook build docs` don't report an error.

## 6. The integration, the specs and the checks

- [x] 6.1 `integration/` follows.
      The `config` of its helper loses `volumes=on`.
      `integration/sandbox-volumes.bats` says that the checkout and the extra checkout are plain directories.
      The agent moves one, `oshbx pull` reports it gone, and the next push puts the tree there again.
      A second `rebuild` brings the directory that the agent persisted back.
      `integration/sandbox-lifecycle.bats` says that `discard` keeps the saved state.
      `integration/state.bats` is new.
      It puts a link, a FIFO and an executable in a persisted directory, and it checks the modes of the copy.
      It also runs `stop` followed by a session, then `prune --state`.
      The drop-in of the job `test-gateway` in `.github/workflows/ci.yml` loses `allow_driver_config = true`.
      Verify: `hk check integration .github` passes.
      The run of the job is a follow-up.
- [x] 6.2 The Purpose of `openspec/specs/sandbox-volumes/spec.md` says that a sandbox gets back the directories
      that the plugins persist from a copy on the machine.
      It also says that the sandbox mounts the volumes that a plugin mounts.
      The lines on `volumes=on` that the old change left there go.
      Verify: `hk check openspec/specs` passes.
- [x] 6.3 The checks pass: `hk check --all`,
      `bats --print-output-on-failure tests` and `openspec validate oshbx-local-state --strict`.
      Verify: each command exits with status 0.
      Result: 698 cases, none red.
      `hk check --all` passes once the errors it found in lines of other changes are fixed in their files.
      Those are comments, a directive of `tests/shell-completion.bats`,
      and a message of `lib/oshbx/state.sh` split over two lines.

## Workflow follow-up

- The run of `Test (gateway)` on GitHub shows the cases of `integration/state.bats` green.
- A session with `docker-mcp` on runs against a gateway that allows the configuration of the driver.
  That gateway isn't the one of the job, so it's a check by hand.
- `oshbx-openshelld-ci` asserts mounts that stay in `integration/`.
  Task 6.1 rewrites those cases.
- `oshbx-plugins-config-list` archives first.
  The delta of `shell-completion` here builds on its text.
- Archive the change after the review of the project.
