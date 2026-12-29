# Proposal

## Why

Today the state of an agent is a volume of the compute driver, and so is every checkout.
That needs a driver plugin that manages volumes, Docker or Podman on the machine,
and `allow_driver_config = true` in the configuration of the gateway.
Without a driver plugin, as with `from=` or `template=`, an agent loses its logins and its sessions at each rebuild.
The state is also in the storage of the daemon, where a user can't see it or remove it.

## What Changes

- **oshbx saves the state of the agents on the machine that runs it.**
  Every pull downloads each directory that a plugin persists with `oshbx_persist` into the state directory of oshbx,
  in a directory per sandbox.
  A sandbox that oshbx creates gets them back before its first session.
  The pull before a push doesn't save.
  A pull while another session uses the sandbox doesn't either.
  `oshbx prune` saves before it deletes a sandbox.
  `oshbx discard` deletes none, and keeps what is saved.
- **The checkout of the project and every extra checkout are plain directories.** oshbx reports one that the agent moved
  or removed as gone, and the next push puts the tree there again.
- **Volumes are for what a plugin mounts.** oshbx passes the driver its configuration
  when a plugin declares `oshbx_mount`, and then alone.
  `allow_driver_config = true` is for the plugins that mount: `docker-mcp` is the bundled one.
- **The saved state is data.** oshbx keeps plain files and directories alone: it drops links and says how many,
  and drops sockets and FIFOs.
  Every file is `0600` and every directory `0700`. oshbx writes a copy beside the last one and renames it into place.
  A pull never replaces a saved copy with nothing.
- **A failure keeps the copy.**
  When a restore fails, oshbx removes the sandbox it was for, so that the next run tries again.
  When the save fails, oshbx warns at the end of a session, and stops before it deletes a sandbox.
- **BREAKING: `oshbx_persist DIR` takes one argument.**
  The suffix was the name of a volume.
  The bundled harnesses change with it.
- **BREAKING: `oshbx prune --state` replaces `--volumes`.** oshbx no longer makes a volume of a sandbox,
  so `--volumes` has nothing left to remove.
  `oshbx prune` keeps the saved state of a sandbox it deletes, and names it.
- **oshbx no longer reads the user of the image.**
  A number was needed for the owner of a persisted volume alone.
- **Tests and docs follow.**
  The tests with mocks check the rules of the copy.
  `integration/` checks them against the real gateway.
  The page on security says where the state is and what it contains.
- **This change replaces `oshbx-volumes-optional`.**
  That change is dropped: its deltas aren't archived, and its folder is deleted when this one is applied.
  Its work in the tree is reworked by the tasks of this change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sandbox-volumes`: a persisted directory becomes a copy that oshbx saves at each pull and puts into a new sandbox.
  Volumes stay for what a plugin mounts alone.
  The requirements on the owner of a volume, on the volumes of the checkouts and on the volumes prune removes go.
- `sandbox-lifecycle`: the checkout is a plain directory.
  Creation, the layout marker, discard and prune work without the volumes of the checkouts, and `prune` gets `--state`.
- `plugin-api`: `oshbx_persist DIR`.
  The suffix reserved to oshbx goes, and a driver prepares the volumes a plugin mounts.
- `bundled-plugins`: the Docker and Podman plugins manage the volumes a plugin mounts alone.
- `bundled-harnesses`: the three harnesses persist directories that oshbx saves.
- `command-interface`: `prune --state` in place of `prune --volumes`.
- `shell-completion`: `--state` in place of `--volumes`.
- `portability`: the gateway needs `allow_driver_config = true` for a plugin that mounts a volume alone.
- `sandbox-image`: the requirement on the user of the image goes.

## Impact

- **Code:** `lib/oshbx/lifecycle.sh` (creation, restore, layout marker) and a new `lib/oshbx/state.sh`
  (save, restore, remove).
  `lib/oshbx/pull.sh` saves on a pull, and `lib/oshbx/sync.sh` changes for the pull before a push,
  and for prune and discard.
  `lib/oshbx/compute_driver.sh` mounts the volumes a plugin mounts alone,
  and `lib/oshbx/plugin.sh` gets `oshbx_persist DIR`.
  `lib/oshbx/sandbox.sh` handles the checkout that a link replaced.
  `oshbx` gets the usage and `--state`.
  The completions `completions/oshbx.{bash,zsh,fish}` and `plugins/{opencode,claude,codex}/plugin.sh` change too.
- **Tests:** `tests/test_helper.bash`, `tests/bin/openshell`
  (downloads with links, FIFOs and modes; failures), `tests/bin/{docker,podman}`,
  `tests/{sandbox-volumes,sandbox-lifecycle,plugin-api,bundled-plugins,bundled-harnesses,shell-completion,sandbox-image,configuration,push,pull}.bats`;
  `integration/` from `oshbx-openshelld-ci` (`sandbox-volumes.bats`, `sandbox-lifecycle.bats`, a new `state.bats`, its
  helper) and the drop-in of the job `test-gateway` in `.github/workflows/ci.yml`.
- **Documentation:** `README.md` and
  `docs/src/{configuration,install,uninstall,commands,security,writing-a-plugin,troubleshooting,plugins}.md`.
  Then the pages `docs/src/plugins/{docker,podman,docker-mcp,claude,codex,opencode}.md`
  and the READMEs of those plugins.
- **Specs:** the Purpose of `openspec/specs/sandbox-volumes/spec.md`.
- **Order:** after `oshbx-openshelld-ci`, which brings `integration/`.
  It also comes after `oshbx-plugins-config-list`, whose text of `shell-completion` the delta here builds on.
  Before `oshbx-sandbox-naming`, which is written against the tree this change leaves.
  It replaces `oshbx-volumes-optional`.
