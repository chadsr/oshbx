# Tasks

Each specification has a test file under `tests/`, named after it, and each of its scenarios is a test case.
A task that says "verify the scenarios of X" lands those cases in the file of X.
A task group lands the tests and the README sections its own work calls for.

## 1. Repository scaffold and tooling

- [x] 1.1 Create the layout: the `oshbx` entry point
      (`#!/usr/bin/env bash`, `set -euo pipefail`, with `log`, `die` and `usage`)
      and the directories `lib/oshbx/`, `agents/`, `plugins/`, `bases/`, `examples/profiles/` and `tests/`.
      Verify `oshbx --force` prints a usage that names every command of the command set and exits 1.
- [x] 1.2 Pin the fifteen development tools in `mise.toml` and generate the lock files in this repository.
      Verify `mise install` succeeds, `mise ls` names exactly biome, editorconfig-checker, hadolint, hk, jactionlint,
      jq, pkl, rumdl, shellcheck, shellharden, shfmt, taplo, typos, yamlfmt and zizmor,
      and the scenario of `verification` "Pinned development tools" named "A lock file" passes.
- [x] 1.3 Add `mise.ci.toml`, which adds the `openshell` CLI from `github:ai-openshell/openshell` to the `ci`
      environment.
      Verify `MISE_ENV=ci mise install` succeeds and `openshell policy lint --help` runs.
- [x] 1.4 Add the lint configuration: `hk.pkl` with the steps of the design, `.shellcheckrc`, `.editorconfig`,
      `.editorconfig-checker.json`, `.yamlfmt.yaml`, `biome.json`, `_typos.toml` and `.gitignore`.
      Verify `hk check --all` passes on the tree,
      and the scenarios of `portability` "The host side is bash" and "Every executable says its interpreter" pass.
- [x] 1.5 Add the policy lint step to `hk.pkl`: each `bases/*/policy.yaml` as it is,
      and each `network.yaml` wrapped in `version: 1` and `network_policies:`, through `openshell policy lint`.
      Verify the scenario of `verification` "The policy files are linted" named "A fragment that is not valid":
      it passes on a valid file and fails on a throwaway invalid one.
- [x] 1.6 Add a digest check to `hk.pkl`: a `FROM` or `COPY --from` line of a Dockerfile under `bases/`,
      `agents/*/image/` or `plugins/*/image/` that names an image without `@sha256:` fails the lint.
      Verify it with a throwaway Dockerfile, then remove that file.
- [x] 1.8 Write `tests/test_helper.bash`: `common_setup` points `HOME`, `XDG_CONFIG_HOME`,
      `XDG_STATE_HOME` and `TMPDIR` into the folder of the test, sets the git identity,
      puts `tests/bin` first on PATH and fails when a mock is not first; `use_bundled KIND NAME` puts a bundled agent,
      plugin or base into the configuration folder of the test;
      `stub_agent NAME [COMMAND...]` writes an agent that registers that command.
      Verify with `tests/command-interface.bats`, whose first case checks the usage,
      run with `bats --recursive --print-output-on-failure tests`,
      and the scenario of `portability` "The tests are bash".
- [x] 1.9 Write the mocks of `tests/bin`, each logging its calls to `$MOCK_LOG`: `openshell`
      (with a filesystem of its own for the checkout of a sandbox under `$OSHBX_TEST_ROOT`,
      markers for sandboxes and providers under `$OSHBX_TEST_SBOX`, `sandbox list -o json`,
      and switches through the environment that make a step fail or print what a test needs), `docker`, `pass`,
      `openspec` and `mise`.
      Verify a case per mock that reads its line from the log.
- [x] 1.10 Write `renovate.jsonc`: `config:best-practices`
      (covering mise, Dockerfiles, GitHub Actions and weekly lock-file maintenance),
      a custom regex manager for `hk.pkl`, and the groups "mise tools", "hk" and "sandbox images" over `bases/`,
      `agents/*/image/` and `plugins/*/image/`.
      Verify it with `renovate-config-validator`.

## 2. The core skeleton

- [x] 2.1 Resolve every location in the entry point through the XDG variables: `OSHBX_CFG`, `STATE_DIR`,
      `OPENSHELL_CFG`, `PROFILES_DIR`, and the parent of the scratch folder, `${TMPDIR:-/tmp}/oshbx`.
      Add to `tests/configuration.bats` the case that fails on a home path written otherwise than in the fallback.
      Verify the scenarios of `configuration` "Locations resolve through the XDG variables",
      "Two fixed host paths" and "Globals for plugins",
      and that the new case fails when `$HOME/.config` is planted in a file of `lib/`.
- [x] 2.2 Write the loader in `lib/oshbx/plugin.sh`: it walks `OSHBX_CFG/agents` and `OSHBX_CFG/plugins`,
      follows a link, and stops on a link whose target is gone, on a name outside the rule,
      on a directory without `plugin.sh` and on an agent named like a command.
      It sources each `plugin.sh` and collects each `sandbox.sh`.
      Verify the scenarios of `configuration` "One configuration folder", "Every directory is on",
      "Names and files are checked" and "A link whose target is gone";
      of `command-interface` "Command names win over agents"; and of `plugin-api` "The plugin file only declares",
      "Anatomy of an agent or plugin" named "The minimum", and "A plugins directory of the project changes nothing".
- [x] 2.3 Write the reader of `config`: `key=value` lines, the settings `agent` and `base`,
      an unknown key stopping oshbx.
      Verify the scenarios of `configuration` "The config file" and "An unknown setting stops oshbx".
- [x] 2.4 Write the declarations and the hook runner in `lib/oshbx/plugin.sh`: `oshbx_agent` per agent,
      refused from a plugin and refused twice from one agent; `oshbx_mount` and `oshbx_persist` with their checks;
      `run_hook` over the agents then the plugins, with `OSHBX_PLUGIN` and `OSHBX_PLUGIN_DIR` set.
      Verify the scenarios of `plugin-api` "An agent registers its command", "A plugin does not register a command",
      "Names", "Declarations", "Hooks run in name order", "A failing hook ends the command",
      "Captured hooks" and "Helpers".
- [x] 2.5 Write the dispatch: the command set, the agent word matched once the loader ran,
      an agent winning over a directory, and a word that names no agent taken as the directory.
      Verify in `tests/command-interface.bats` every scenario of `command-interface` but "An agent is named",
      which starts a session and is covered by group 10.
- [x] 2.6 Write the choice of the default agent and the stop when none can be chosen.
      Verify the scenarios of `configuration` "The agent named in config", "The only agent",
      "No agent can be chosen" and "Commands that need no agent".
- [x] 2.7 Write the resolution of `[dir]`: the top level of its repository, the refusals, the name of the sandbox,
      `TARGET`, `STATE`, `CONFLICTS` and `PREFIX`.
      Verify the scenarios of `sandbox-lifecycle` "A repository oshbx can work with", "A repository with no commit"
      (the case "No commit"),
      "Name of a sandbox" and "The checkout in the sandbox", and of `command-interface` "Directory resolution".
- [x] 2.8 Write the scratch folder: a directory under its parent, made for the user alone,
      refused when the parent belongs to another user or is writable by others,
      and removed at exit unless a step asked to keep it.
      Verify the scenarios of `sessions` "The scratch folder".
- [x] 2.9 Write the sync lock on descriptor 7: taken by every command for its whole run,
      and waited for up to 60 seconds when another command holds it.
      Verify the scenario of `sessions` "The sync lock" named "A sync in flight",
      with `oshbx stop` as the command that waits.
- [x] 2.10 Add to `tests/plugin-api.bats` the case that fails when the entry point or a file of `lib/` names `opencode`
      or `claude`.
      Verify the scenario of `plugin-api` "The core names no tool": it passes,
      and fails when one of the two words is planted in a file of `lib/`.
- [x] 2.11 Start the README: the title, what oshbx does, the commands table,
      the configuration folder with each location in its environment-variable form,
      and the requirements of `portability` "What oshbx needs on the host".
      Verify `hk check --all` passes on it,
      and the scenario "The requirements in the README" passes in `tests/portability.bats`.

## 3. Talking to the sandbox

- [x] 3.1 Write `sx`, `up` and `down` in the entry point: standard input closed, the lock descriptors closed,
      `--no-login-shell` for a command.
      Verify the scenario of `sandbox-calls` "A command in the sandbox" in `tests/sandbox-calls.bats`,
      reading the line of the mock.
- [x] 3.2 Write `rsh` and `sandbox_text`: the fragment of every agent and plugin that has one,
      then `lib/oshbx/sandbox.sh`, sent as the text of `sh -c` with `$0` as `oshbx`; standard output through `clean`;
      standard error into a file of the scratch folder, capped at 2 MiB, then cleaned.
      Verify the scenarios of `sandbox-calls` "An unknown command", "A flood on stderr",
      "A failing step" and "Any locale".
- [x] 3.3 Write `lib/oshbx/sandbox.sh`, POSIX sh, up to the commands that need no upload: the git hardening,
      `worktree_tree` through the scratch index, `tree`, `anchor`, `unsynced`, `has-checkout`, `marker`, `marker-read`,
      and the fallback to `oshbx_<command>`.
      Verify each command with a case in `tests/sandbox-calls.bats` against the filesystem of the mock,
      and the scenarios "A planted hook", "A planted diff driver or fsmonitor", "What the sandbox prints is text" and,
      of `portability`, "Parsed as sh", and of `plugin-api`, "Sandbox fragments".

## 4. The sandbox and the push

- [x] 4.1 Write `sandbox_info`, `start_sandbox` and `stop_sandbox` in `lib/oshbx/lifecycle.sh`:
      a sandbox OpenShell does not know is told apart from one that cannot be read;
      one in Error is stopped before it is started; a start that fails shows what OpenShell said;
      a stop that fails warns with the command.
      Verify the scenarios of `sandbox-lifecycle` "In Error", "It does not start" and "It cannot be stopped",
      through `oshbx push`.
- [x] 4.2 Write the state file (`state`, `save_state` through a temporary file) and the unknown sandbox
      (`unknown_sandbox`, `unknown_or_gone`).
      Verify the scenarios of `sandbox-lifecycle` "An unknown sandbox is left alone" named "A push" and "A push
      while it cannot be read", and "Stopping an unknown sandbox loses nothing", and of `push` "The sandbox must start".
- [x] 4.3 Write `prepare` and `subs` in `lib/oshbx/sandbox.sh`, and `push` in `lib/oshbx/sync.sh`:
      the bundle of the commits the sandbox lacks, the checkout made anew, the files deleted on the host,
      the upload skipped when the tree is empty.
      Verify the scenarios of `push` "A deleted file", "A staged rename", "A new commit on the host",
      "An empty checkout is not uploaded", "Untracked files in the sandbox" and "A submodule".
- [x] 4.4 Write the hooks of the push and what it records: `push_clean` for all, then `push_post` for all;
      the pushed tree recorded, a text that is not a tree id refused; `push_check`; the git identity;
      the state file written.
      Verify the scenarios of `push` "The tree that was pushed is recorded", "What the upload left out is named",
      "The git identity goes along" and "The state after a push",
      and of `plugin-api` "Removals before installs" and "push_post is part of what was sent".
- [x] 4.5 Write the exit trap of a command that used a sandbox: it stops the sandbox when the command ends,
      also when the command failed.
      Verify with the log of the mock that `sandbox stop` follows a push that failed and one that succeeded,
      and the scenario of `sandbox-lifecycle` "Stop at the end" named "It cannot be stopped".
- [x] 4.6 Write in the README the section on how a push works and the section "Writing a plugin": the rules,
      the declarations, each hook and when it runs, and the helpers.
      Verify `hk check --all` passes, and a case in `tests/plugin-api.bats` finds in the README every hook the core
      calls, and in the core every hook the README names.

## 5. The pull

- [x] 5.1 Write `snap` in `lib/oshbx/sandbox.sh` and the read side of `pull` in `lib/oshbx/pull.sh`: the start,
      `has-checkout`, `snap`, `fetch` with its checks, and the name of the step that failed.
      Verify the scenarios of `pull` "Nothing to pull" and "The sandbox must be there",
      of `pull-recovery` "What comes from the sandbox is checked"
      (but "A path under .git")
      and "A sandbox that does not start", and of `sandbox-calls` "A failed step fails the command".
- [x] 5.2 Write the merge: the refs `refs/oshbx-sync/<sandbox>.host`, `.sandbox` and `.merged`; `snap_tree`; `entries`;
      `merge_tree` with `--merge-base`, and through three commits for an older git.
      Verify the scenarios of `pull` "A three-way merge in git's own way", "A file only the host changed stays",
      "Edits come back uncommitted", "A change of type,
      and a name with a space" and "Every version is kept before anything is written".
- [x] 5.3 Write the protection of the host: the work the sandbox undid,
      the `.gitignore` and `.gitattributes` it changed, the paths the host ignores, a rename onto an ignored name,
      the trees to apply the patch from and to, and the error when a file cannot be kept.
      Verify the scenarios of `pull-conflicts` "Uncommitted work is never undone",
      "Modes are kept too" and "Files that decide what oshbx carries";
      of `pull` "Ignored paths are not pulled" and "A rename onto an ignored name is refused";
      of `pull-recovery` "Never through a link",
      "Nothing is written when it cannot be kept"
      and "What comes from the sandbox is checked" named "A path under .git".
- [x] 5.4 Write the write: each file copied aside, signals ignored meanwhile, `git apply --check` then `git apply`,
      the files put back when the apply stops, the scratch folder kept when a copy stays,
      and the check of what was written.
      Verify the scenarios of `pull-recovery` "A write that stopped is put back", "Copies that cannot be put back",
      "What is put back, exactly", "Signals while the files are written",
      "A pull at a session's exit" and "Nothing is copied aside, nothing is written",
      and of `pull` "What was written is checked".
- [x] 5.5 Write what becomes of the commits: the bundle, the parked ref and its suffix,
      the fast-forward and its conditions, `--force`, and the refusal of a checkout that is not on top.
      Verify the scenarios of `pull` "The commits of the sandbox fast-forward the branch",
      "A fast-forward leaves what was staged in the working tree", "Commits that cannot fast-forward wait on a ref",
      "The host's commits are kept", "Not on top of the pushed commit",
      "Forced pull" and "A stash stays in the sandbox", and of `command-interface` "An option elsewhere".
- [x] 5.6 Write the conflicts: the stages written into the index, the index left alone when it must be,
      the conflicts file, the check for conflicts pending, and the hints.
      Verify the scenarios of `pull-conflicts` "A clash in a file", "Conflicts are recorded",
      "Unresolved conflicts block", "Resolution is detected",
      "The index is left alone when it must be" and "How to resolve a conflict".
- [x] 5.7 Write the recovery: the pull marked as in progress, the next one going on from the `.host` ref,
      an index that cannot be written, and a state file that cannot be written before or after the merge.
      Verify the scenarios of `pull-recovery` "An interrupted pull is finished by the next one",
      "The index could not be written", "The state file before the merge" and "The state file after the merge",
      and of `sandbox-calls` "A name with control characters".
- [x] 5.8 Write the end of a pull: the state saved, the tree anchored in the sandbox,
      and the sandbox stopped unless a session runs.
      Verify the scenarios of `pull` "The state after a pull"; of `sandbox-calls` "After a pull",
      "A git gc after a push", "A tree handed to a pull" and "A ref that cannot be written";
      and of `sandbox-lifecycle` "Stop at the end" named "A failed pull".
- [x] 5.9 Write the pull before a push, and the push that waits for unresolved conflicts.
      Verify the scenarios of `push` "A push pulls first" and "The state is emptied before the upload",
      and of `pull-conflicts` "Unresolved conflicts block" named "Keeping the file goes in".
- [x] 5.10 Write in the README how a pull works, the state folder and its files,
      the troubleshooting entries of the pull, and the limits.
      Verify `hk check --all` passes, and a case in `tests/pull.bats` finds in the entry point every command the
      troubleshooting section names.
- [x] 5.11 Make a repository in git's SHA-256 object format work like any other:
      the checkout oshbx makes takes the object format of the repository, ids of both lengths are read,
      the null id of the index and the empty tree follow the form, and a pull refuses a checkout in another form.
      Verify the scenarios of `push` "The checkout is made anew" named "A repository in the SHA-256 object format"
      and "A checkout in another object format";
      of `pull` "A three-way merge in git's own way" named "A repository in the SHA-256 object format",
      and "A checkout in another object format";
      of `sandbox-lifecycle` "Discard keeps the whole tree of an unknown sandbox" named "In the SHA-256 object format";
      and that `tests/image.sh` runs the sandbox side for a repository in each form.

## 6. Extra checkouts and discard

- [x] 6.1 Write the extra checkouts: the `checkouts` hooks, the checks of a line, the lock and the state file of each,
      the push of each after the project, `push_all_post`, and the pull of each.
      Verify every scenario of `extra-checkouts` but "A host checkout that is gone" and "Not replaced
      while a host checkout is gone", and the scenario of `plugin-api` "push_all_post".
- [x] 6.2 Write the pull of an extra checkout whose host checkout is gone: a warning, the work left in the sandbox,
      the state file kept.
      Verify the scenario of `extra-checkouts` "A host checkout that is gone".
- [x] 6.3 Write `keep_tree` and `discard`.
      Verify every scenario of `sandbox-lifecycle` from "Discard keeps a copy first" to "A discard
      that cannot start the sandbox".
- [x] 6.4 Write the extra checkouts in the README: the hook, the line it prints, and the checks of a line.
      Verify `hk check --all` passes on it.

## 7. Setup and diagnose

- [x] 7.1 Write the profiles and `oshbx setup` in `lib/oshbx/setup.sh`: `profiles`, the stamp, the `secret` protocol,
      the import or the update of each profile, the providers, and the running sandboxes that confirm an update.
      Verify every scenario of `setup` but "An example to copy",
      "Sandboxes of other tools are left alone" and "A plugin that names a credential is asked first",
      and the scenario of `plugin-api` "Setup hooks".
- [x] 7.2 Write `oshbx diagnose` in `lib/oshbx/diagnose.sh`: `link`, the links of the core, the pending image,
      the check that an agent is on, and the hooks.
      Verify every scenario of `diagnose`, and the scenario of `plugin-api` "The diagnose hook".
- [x] 7.3 Add a provider profile to copy under `examples/profiles/`.
      Verify the scenario of `setup` "An example to copy", and that `openshell profile lint -f` passes on the file.
- [x] 7.4 Write the sections on `oshbx setup` and `oshbx diagnose` in the README.
      Verify `hk check --all` passes on them,
      and the scenario of `sandbox-volumes` "Mounts go through the driver's configuration" named "The README".

## 8. Bases, the image chain and the policy

- [x] 8.1 Write `bases/alpine/`: a `Dockerfile` from `alpine` pinned by digest, with `bash`, `git`, `ca-certificates`,
      a passwd entry for uid 1000 whose shell is `/bin/bash`, `HOME=/sandbox`, `USER 1000`,
      the `/sandbox` skeleton and the XDG variables unset; and a `policy.yaml` with `version: 1`,
      Landlock as a hard requirement, `read_only`
      as `[/bin, /usr, /lib, /etc, /proc, /var/log, /dev/urandom]` on one line and `read_write` as `[/tmp, /dev/null]`.
      Verify hadolint and the policy lint pass,
      the scenarios of `sandbox-image` "What a base holds" and "The XDG variables stay unset in a sandbox",
      of `portability` "The image layers are POSIX sh" and of `sandbox-policy` "Landlock is a hard requirement" pass,
      the chain builds on it with every agent and every plugin layer,
      and that `docker build` followed by
      `docker run --rm --network none <image> sh -c 'bash --version && git --version && echo $HOME'` prints `/sandbox`.
- [x] 8.2 Write the chain in `lib/oshbx/lifecycle.sh`: the stages in order, the hash of the inputs and the label,
      the base tagged by the hash of its files, the staging that follows links,
      each layer built with `--build-arg BASE=<tag>`, the temporary tags removed, `oshbx-sandbox` at the end,
      and the clear failures before anything is built.
      Verify with the docker mock, through `oshbx rebuild`, the scenarios of `sandbox-image` "Agents then plugins",
      "The tag is passed on", "The inputs of an image", "Built again when the inputs change",
      "The base is built by its own hash", "Temporary tags are removed",
      "The files of a layer are staged following links",
      "Clear failures before anything is built" and "An image that does not build".
- [x] 8.3 Write the checks after the build: the `USER` read and refused when it is not a number,
      `git --version` with no network, the `image_built` hooks, and the tag removed when a check fails.
      Verify the scenarios of `sandbox-image` "The image is checked before it is used" and "The user of the image",
      and of `plugin-api` "The image check hook".
- [x] 8.4 Write the volumes: the creation with the labels of OpenShell,
      the change of owner of a new persisted volume to the user of the image, and the mounts passed to the create.
      Verify the scenarios of `sandbox-volumes` "A persisted volume", "An existing volume keeps its owner",
      "A missing volume is created", "The owner of a new persisted volume" and "A mounted volume".
- [x] 8.5 Write the assembly of the policy: the static half, the fragments in order,
      the checks before anything is built, the targets of the read-only mounts, and the lint before a create.
      Verify every scenario of `sandbox-policy` in `tests/sandbox-policy.bats`,
      and the scenario of `plugin-api` "Anatomy of an agent or plugin" named "Everything".
- [x] 8.6 Write `rebuild` to the end: every stage built without the layer cache, then the sandbox created, no agent run,
      and no commit needed.
      Verify the scenarios of `sandbox-image` "Rebuild" and of `sandbox-lifecycle` "A repository with no commit".
- [x] 8.7 Write in the README the sections on the image (the base, a layer, how to write one), on the policy
      (a fragment and its rules) and on the volumes.
      Verify `hk check --all` passes, and the scenarios of `sandbox-image` "Pinned by digest"
      and of `sandbox-volumes` "Mounts go through the driver's configuration" named "The created sandbox".

## 9. Bringing a sandbox up to date

- [x] 9.1 Write the creation: one provider per profile, the volumes, the state file written first,
      `sandbox create` with the image, the policy, the mounts and the annotation, then the marker.
      Verify the scenarios of `sandbox-lifecycle` "The state file",
      "Creation" and "A failed creation leaves nothing to stop".
- [x] 9.2 Write the marker and the replacement: the marker computed from the layout, the image and a hash of the mounts,
      the policy and the profiles; a differing marker means a pull and then a replacement;
      work that was not pulled refuses it.
      Verify the scenarios of `sandbox-lifecycle` "The layout marker",
      "Not replaced with unsynced work" and "A pull before a replacement",
      and of `extra-checkouts` "Not replaced while a host checkout is gone".
- [x] 9.3 Write the step a session and `rebuild` share: the profiles as last set up, Docker there,
      the image built when its inputs changed, and the sandbox created, started or replaced.
      Verify the scenarios of `sessions` "The sandbox is brought up to date" through `oshbx rebuild`,
      and of `sandbox-volumes` "A changed set of volumes replaces the sandbox"
      and `sandbox-lifecycle` "One sandbox per repository".
- [x] 9.4 Write `oshbx ls`: the name, the checkout, and the agents with a session.
      Verify the scenario of `sandbox-lifecycle` "Listing sandboxes" named "Sandbox and checkout".
- [x] 9.5 Write `oshbx halt`: every sandbox of oshbx that is not Stopped, without a session,
      and with its sync lock free; the wait for the gateway.
      Verify the scenarios of `sandbox-lifecycle` "Halt" named "Unused sandboxes" and "The gateway does not answer",
      and of `setup` "Sandboxes of other tools are left alone".

## 10. Sessions, and side by side

- [x] 10.1 Write the session: the locks, `session_pre` for the chosen agent and the plugins,
      the sandbox brought up to date, the push, the agent run in the directory the user named, the pull at exit,
      the exit status, and the sandbox stopped when a step fails.
      Verify the scenarios of `sessions` "The sequence of a session",
      "Pull at exit" and "A failed start stops the sandbox";
      of `plugin-api` "session_pre runs for the chosen agent alone" and "What a hook may read";
      of `command-interface` "An agent is named" and "Session exit status";
      and of `configuration` "oshbx writes nothing there".
- [x] 10.2 Write the session lock and `session_runs`: one session per agent, the four commands refused under a session,
      and `pull` alongside.
      Verify the scenarios of `sessions` "The session lock", "One session per agent",
      "Commands refused under a live session" and "oshbx pull runs alongside a session".
- [x] 10.3 Write joining and leaving: a session that finds another pulls,
      checks that nothing would be built or replaced, and runs its agent without an upload;
      each session pulls at its end, and the last stops the sandbox.
      Verify the scenarios of `sessions` "Joining a running sandbox", "A joining session never rebuilds or replaces",
      "Leaving" and "Switching agents"; and of `sandbox-lifecycle` "Listing sandboxes" named "A session"
      and "Halt" named "One with a session" and "A sandbox being synced".
- [x] 10.4 Write `tests/real.sh`: a scratch repository,
      a configuration folder of the script's own with the real profiles linked in and a stub agent, `oshbx rebuild`,
      `oshbx push`, the agent played through `openshell sandbox exec`, `oshbx pull`, the check, and the cleanup.
      Verify the scenario of `verification` "A run against a real gateway" named "It passes":
      the script prints `real sandbox: ok` against the real gateway and leaves no sandbox, volume or state file behind.
- [x] 10.5 Extend `tests/real.sh` to two agents: a session of the first running, `oshbx <second>` joining,
      the edit of the first seen by the second, the first to quit leaving the sandbox up, and the last stopping it.
      Verify the scenario named "A second agent joins": the script prints `real sandbox: ok` against the real gateway.
      This is the first check that two sessions can run in one sandbox.
- [x] 10.6 Write in the README the sections on sessions, on working side by side, on what sharing costs,
      and on the limits.
      Verify the scenarios of `sessions` "Agents are not isolated from each other" and "Nothing syncs on its own",
      and of `plugin-api` "No isolation between plugins".

## 11. The plugins pass and skills

- [x] 11.1 Write `plugins/pass`: its `secret` hook and its README.
      Verify the scenarios of `bundled-plugins` "The credentials in pass" in `tests/bundled-plugins.bats`,
      and of `setup` "A plugin that names a credential is asked first".
- [x] 11.2 Write `plugins/skills`: its `push_clean` and `push_post`, and its README.
      Verify the scenarios of `bundled-plugins` "The skills of the host" and "The host's skills
      and configuration go in through their plugins" named "Both plugins off".

## 12. OpenCode, mise and openspec

- [x] 12.1 Write `agents/opencode` without its layer: `plugin.sh`
      (the command registered, the two volumes persisted, `push_clean`, `push_post`, `image_built`),
      `network.yaml` and `README.md`.
      Verify the scenarios of `bundled-agents` "The shape of a bundled agent", "The endpoints of OpenCode",
      "OpenCode persists its sessions", "What OpenCode removes", "What OpenCode copies in",
      "OpenCode checks its image" and "An agent's README".
- [x] 12.2 Write `agents/opencode/image/`:
      a `Dockerfile` with `ARG BASE` and `FROM ${BASE}`
      that copies `/usr/local/bin/opencode` from `ghcr.io/anomalyco/opencode` pinned by digest,
      fails naming the base when the binary does not exist for its libc,
      and puts `opencode.jsonc` and `sandbox.AGENTS.md` under `/etc/opencode/`; and write those two files.
      Verify the scenarios of `bundled-agents` "The OpenCode layer", "The sandbox configuration of OpenCode",
      "The agent is told how work returns",
      "The agent is told what stays behind" and "The agent is told what it cannot do";
      of `sandbox-image` "A layer adds one thing" and "A layer builds on every base";
      and that `docker run --rm --network none oshbx-sandbox opencode --version` runs once the chain is built.
- [x] 12.3 Write `plugins/mise`: its layer with `mise` and `/etc/profile.d/mise.sh`, `image_built`, `network.yaml`,
      `sandbox.sh`, the install after a push, the warning when the assembled policy holds none of its endpoints,
      and its README.
      Verify the scenarios of `bundled-plugins` "The mise layer",
      "The tools of a repository" and "The endpoints of mise".
- [x] 12.4 Write `plugins/openspec`: its layer with the `openspec` binary, the `checkouts` hook, `push_clean`,
      `push_post`, `push_all_post`, and its README.
      Verify the scenarios of `bundled-plugins` "The openspec layer", "The store a repository declares",
      "The openspec configuration goes in", "A repository chooses its stores" and, with every bundled plugin written,
      "The README of a bundled plugin".

## 13. Claude Code

- [x] 13.1 Take from the documentation of Claude Code how its binary is installed on each base,
      where it keeps its configuration and its state, and which endpoints it needs.
      Write it in the README of its agent, with its source.
      Verify the README states the three, and that the binary it names exists for glibc and for musl,
      or which base it does not support.
- [x] 13.2 Write `agents/claude` with the shape of OpenCode.
      Verify the scenarios of `bundled-agents` "The Claude Code agent",
      "Claude Code follows its documentation" and "Both agents run on the base" named "Alpine",
      and of `sandbox-image` "Agents then plugins";
      and that `docker run --rm --network none oshbx-sandbox claude --version` runs once the chain is built.
- [x] 13.3 Run the sandbox side under ash.
      Verify the scenario of `portability` "Ash":
      `tests/image.sh` parses the text of `sandbox.sh` with `sh -n` in the alpine image and runs it there;
      and one command runs through `rsh` in a sandbox made from that image, in `tests/real.sh`.

## 14. Final checks

- [x] 14.1 Run `hk check --all` and `bats --recursive --print-output-on-failure tests` on a clean tree.
      Verify the scenarios of `verification` "One lint command", "The lint steps", "The test suite",
      "Every external tool is a mock", "The tests touch nothing of the developer" and "A test chooses what is on",
      and that every scenario under `specs/` has a case under `tests/`.
- [x] 14.2 Read the README against the tool in a scratch repository.
      Verify each command it shows runs as written,
      and that of `configuration` "Locations resolve through the XDG variables" holds
      for every location the README names.

## Workflow follow-up

- Archive the change once the tasks are done, with `openspec archive oshbx-core`.
  That creates the twenty specifications under `openspec/specs/`.
