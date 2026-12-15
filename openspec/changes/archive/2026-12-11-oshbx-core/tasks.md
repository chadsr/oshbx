# Tasks

Each specification has a test file under `tests/`, named after it, and each of its scenarios is a test case.
A task that says “verify the scenarios of X” puts those cases into the file of X.
Each task group adds the tests and the README sections its own work calls for.

## 1. Repository scaffold and tooling

- [x] 1.1 Create the layout: the `oshbx` entry point
      (`#!/usr/bin/env bash`, `set -euo pipefail`, with `log`, `die` and `usage`)
      and the directories `lib/oshbx/`, `agents/`, `plugins/`, `bases/`, `examples/profiles/` and `tests/`.
      Verify `oshbx --force` prints a usage that gives every command of the command set and exits 1.
- [x] 1.2 Pin the fifteen development tools in `mise.toml` and generate the lock files in this repository.
      Verify `mise install` succeeds, `mise ls` names biome, editorconfig-checker, hadolint, hk, jactionlint, jq, pkl,
      rumdl, shellcheck, shellharden, shfmt, taplo, typos, yamlfmt and zizmor alone,
      and the scenario of `verification` “Pinned development tools” named “A lock file” passes.
- [x] 1.3 Add `mise.ci.toml`, which adds the `openshell` command from `github:ai-openshell/openshell` to the `ci`
      environment.
      Verify `MISE_ENV=ci mise install` succeeds and `openshell policy lint --help` runs.
- [x] 1.4 Add the lint configuration: `hk.pkl` with the steps of the design, `.shellcheckrc`, `.editorconfig`,
      `.editorconfig-checker.json`, `.yamlfmt.yaml`, `biome.json`, `_typos.toml` and `.gitignore`.
      Verify `hk check --all` passes on the tree,
      and the scenarios of `portability` “The host side is bash” and “Every executable says its interpreter” pass.
- [x] 1.5 Add the policy lint step to `hk.pkl`: each `bases/*/policy.yaml` as it's,
      and each `network.yaml` wrapped in `version: 1` and `network_policies:`, through `openshell policy lint`.
      Verify the scenario of `verification` “Linting of the policy files” named “A fragment that is not valid”:
      it passes on a valid file and fails on a throwaway invalid one.
- [x] 1.6 Add a digest check to `hk.pkl`: a `FROM` or `COPY --from` line of a Dockerfile under `bases/`,
      `agents/*/image/` or `plugins/*/image/` that gives an image without `@sha256:` fails the lint.
      Verify it with a throwaway Dockerfile, then remove that file.
- [x] 1.8 Write `tests/test_helper.bash`: `common_setup` points `HOME`, `XDG_CONFIG_HOME`,
      `XDG_STATE_HOME` and `TMPDIR` into the folder of the test, sets the git identity,
      puts `tests/bin` first on PATH and fails when a mock isn't first.
      `use_bundled KIND NAME` puts a bundled agent, plugin or base into the configuration folder of the test.
      `stub_agent NAME [COMMAND...]` writes an agent that registers that command.
      Verify with `tests/command-interface.bats`, whose first case checks the usage,
      run with `bats --recursive --print-output-on-failure tests`,
      and the scenario of `portability` “The tests are bash.”
- [x] 1.9 Write the mocks of `tests/bin`, each logging its calls to `$MOCK_LOG`: `openshell`
      (with a filesystem of its own for the checkout of a sandbox under `$OSHBX_TEST_ROOT`,
      markers for sandboxes and providers under `$OSHBX_TEST_SBOX`, `sandbox list -o json`,
      and switches through the environment that make a step fail or print what a test needs), `docker`, `pass`,
      `openspec` and `mise`.
      Verify a case per mock that reads its line from the log.
- [x] 1.10 Write `renovate.jsonc`: `config:best-practices`
      (covering mise, Dockerfiles, GitHub Actions and weekly lock-file maintenance),
      a custom manager of regular expressions for `hk.pkl`,
      and the groups “mise tools,” “hk” and “sandbox images” over `bases/`, `agents/*/image/` and `plugins/*/image/`.
      Verify it with `renovate-config-validator`.

## 2. The core skeleton

- [x] 2.1 Resolve every location in the entry point through the XDG variables: `OSHBX_CFG`, `STATE_DIR`,
      `OPENSHELL_CFG`, `PROFILES_DIR`, and the parent of the scratch folder, `${TMPDIR:-/tmp}/oshbx`.
      Add to `tests/configuration.bats` the case that fails on a home path written otherwise than in the fallback.
      Verify the scenarios of `configuration` “Locations resolve through the XDG variables,” “Fixed host paths”
      and “Globals for plugins,” and that the new case fails when a file of `lib/` contains `$HOME/.config`.
- [x] 2.2 Write the loader in `lib/oshbx/plugin.sh`.
      It walks `OSHBX_CFG/agents` and `OSHBX_CFG/plugins` and follows a link.
      It stops on a link without a target, on a name outside the rule,
      on a directory without `plugin.sh` and on an agent named like a command.
      It sources each `plugin.sh` and collects each `sandbox.sh`.
      Verify the scenarios of `configuration` “One configuration folder,” “Every directory is on,” “Checks on names
      and files” and “A link without a target”; of `command-interface` “Command names win over agents”;
      and of `plugin-api` “The plugin file declares without acting,” “Anatomy of an agent
      or plugin” named “The smallest plugin,” and “A plugins directory of the project has no effect.”
- [x] 2.3 Write the reader of `config`: `key=value` lines, the settings `agent` and `base`,
      an unknown key stopping oshbx.
      Verify the scenarios of `configuration` “The config file” and “An unknown setting stops oshbx.”
- [x] 2.4 Write the declarations and the hook runner in `lib/oshbx/plugin.sh`: `oshbx_agent` per agent,
      refused from a plugin and refused twice from one agent; `oshbx_mount` and `oshbx_persist` with their checks;
      `run_hook` over the agents then the plugins, with `OSHBX_PLUGIN` and `OSHBX_PLUGIN_DIR` set.
      Verify the scenarios of `plugin-api` “An agent registers its command,” “A plugin doesn't register a command,”
      “Names,” “Declarations,” “Hooks run in name order,” “A failing hook ends the command,” “Captured hooks” and
      “Helpers.”
- [x] 2.5 Write the dispatch: the command set and the agent word matched once the loader ran.
      An agent comes before a directory, and a word that isn't an agent is the directory.
      Verify in `tests/command-interface.bats` every scenario of `command-interface` but “An agent on the command line,”
      which starts a session.
      Group 10 covers that one.
- [x] 2.6 Write the choice of the default agent and the stop when oshbx has no agent to choose.
      Verify the scenarios of `configuration` “The agent named in config,” “The one agent on,” “Without an agent”
      and “Commands without an agent.”
- [x] 2.7 Write the resolution of `[dir]`: the top level of its repository and the refusals.
      The resolution gives the name of the sandbox, `TARGET`, `STATE`, `CONFLICTS` and `PREFIX`.
      Verify the scenarios of `sandbox-lifecycle` “A repository oshbx can work with,” “A repository with no commit”
      (the case “No commit”),
      “Name of a sandbox” and “The checkout in the sandbox,” and of `command-interface` “Directory resolution.”
- [x] 2.8 Write the scratch folder.
      It's a directory under its parent,
      made for the user alone and refused when the parent belongs to another user
      or is writable by others. oshbx removes it at exit unless a step asked to keep it.
      Verify the scenarios of `sessions` “The scratch folder.”
- [x] 2.9 Write the sync lock on descriptor 7: taken by every command for its whole run,
      and waited for up to 60 seconds when another command holds it.
      Verify the scenario of `sessions` “The sync lock” named “A sync in flight,” with `oshbx stop` as the command
      that waits.
- [x] 2.10 Add to `tests/plugin-api.bats` the case that fails when the entry point or a file of `lib/` names `opencode`
      or `claude`.
      Verify the scenario of `plugin-api` “The core refers to no tool”: it passes,
      and fails when a file of `lib/` contains one of the two words.
- [x] 2.11 Start the README with the title, what oshbx does, and the commands table.
      It also has the configuration folder with each location in its environment-variable form,
      and the requirements of `portability` “What oshbx needs on the host.”
      Verify `hk check --all` passes on it,
      and the scenario “The requirements in the README” passes in `tests/portability.bats`.

## 3. Talking to the sandbox

- [x] 3.1 Write `sx`, `up` and `down` in the entry point: standard input closed, the lock descriptors closed,
      `--no-login-shell` for a command.
      Verify the scenario of `sandbox-calls` “A command in the sandbox” in `tests/sandbox-calls.bats`,
      reading the line of the mock.
- [x] 3.2 Write `rsh` and `sandbox_text`: the fragment of every agent and plugin that has one,
      then `lib/oshbx/sandbox.sh`, sent as the text of `sh -c` with `$0` as `oshbx`.
      Standard output goes through `clean`.
      Standard error goes into a file of the scratch folder, capped at 2 MiB, then cleaned.
      Verify the scenarios of `sandbox-calls` “An unknown command,” “A flood on stderr,” “A failing step”
      and “Any locale.”
- [x] 3.3 Write `lib/oshbx/sandbox.sh`, POSIX sh, up to the commands that work without an upload: the git hardening,
      `worktree_tree` through the scratch index, `tree`, `anchor`, `unsynced`, `has-checkout`, `marker`, `marker-read`,
      and the fallback to `oshbx_<command>`.
      Verify each command with a case in `tests/sandbox-calls.bats` against the filesystem of the mock,
      and the scenarios “A planted hook,” “A planted diff driver or fsmonitor,” “Ids alone go into the host's git” and,
      of `portability`, “Parsed as sh,” and of `plugin-api`, “Sandbox fragments.”

## 4. The sandbox and the push

- [x] 4.1 Write `sandbox_info`, `start_sandbox` and `stop_sandbox` in `lib/oshbx/lifecycle.sh`:
      `sandbox_info` tells a sandbox OpenShell doesn't know apart from one that oshbx can't read.
      `start_sandbox` stops a sandbox in Error before it starts it.
      A start that fails shows what OpenShell said.
      `stop_sandbox` warns with the command when a stop fails.
      Verify the scenarios of `sandbox-lifecycle` “In Error,” “It doesn't start” and “A stop
      that fails,” through `oshbx push`.
- [x] 4.2 Write the state file (`state`, `save_state` through a temporary file) and the unknown sandbox
      (`unknown_sandbox`, `unknown_or_gone`).
      Verify the scenarios of `sandbox-lifecycle` “An unknown sandbox remains untouched” named “A push” and “A push
      while it's unreadable,” and “Stopping an unknown sandbox loses nothing,” and of `push` “The sandbox must start.”
- [x] 4.3 Write `prepare` and `subs` in `lib/oshbx/sandbox.sh`, and `push` in `lib/oshbx/sync.sh`:
      the bundle of the commits the sandbox lacks and the checkout made anew,
      the files deleted on the host and the upload that `push` skips when the tree is empty.
      Verify the scenarios of `push` “A deleted file,” “A staged rename,” “A new commit on the host,” “An empty checkout
      isn't uploaded,” “Untracked files in the sandbox” and “A submodule.”
- [x] 4.4 Write the hooks of the push and what it records: `push_clean` for all, then `push_post` for all.
      The push records the pushed tree and refuses a text that is not a tree id.
      Write `push_check`, the git identity, and the state file too.
      Verify the scenarios of `push` “Recording the pushed tree,” “Naming the files the upload left out,” “The git
      identity goes along” and “The state after a push,” and of `plugin-api` “Removals before installs” and “push_post
      is part of the upload.”
- [x] 4.5 Write the exit trap of a command that used a sandbox: it stops the sandbox when the command ends,
      also when the command failed.
      Verify with the log of the mock that `sandbox stop` follows a push that failed and one that succeeded,
      and the scenario of `sandbox-lifecycle` “Stop at the end” named “A stop that fails.”
- [x] 4.6 Write in the README the section on how a push works and the section “Writing a plugin” with the rules,
      the declarations, each hook and when it runs, and the helpers.
      Verify `hk check --all` passes, and a case in `tests/plugin-api.bats` finds in the README every hook the core
      calls, and in the core every hook the README names.

## 5. The pull

- [x] 5.1 Write `snap` in `lib/oshbx/sandbox.sh` and the read side of `pull` in `lib/oshbx/pull.sh`: the start,
      `has-checkout`, `snap`, `fetch` with its checks, and the name of the step that failed.
      Verify the scenarios of `pull` “Nothing to pull”
      and “The sandbox must be there,” of `pull-recovery` “oshbx checks what comes from the sandbox”
      (but “A path under .git”)
      and “A sandbox that doesn't start,” and of `sandbox-calls` “A failed step fails the command.”
- [x] 5.2 Write the merge: the refs `refs/oshbx-sync/<sandbox>.host`, `.sandbox` and `.merged`; `snap_tree`; `entries`;
      `merge_tree` with `--merge-base`, and through three commits for an older git.
      Verify the scenarios of `pull` “A three-way merge in git's own way,” “A file changed by the host alone stays,”
      “Edits come back uncommitted,” “A change of type, and a name with a space” and “oshbx keeps every version before a
      pull writes anything.”
- [x] 5.3 Write the protection of the host.
      It covers the work the sandbox undid, the `.gitignore` and `.gitattributes` it changed,
      the paths the host ignores and a rename onto an ignored name.
      It also covers the trees to apply the patch from and to, and the error when oshbx can't keep a file.
      Verify the scenarios of `pull-conflicts` “Uncommitted work is never undone,” “Modes count as well” and “Files
      that say what oshbx brings back”; of `pull` “Ignored paths aren't pulled”
      and “oshbx refuses a rename onto an ignored name”;
      of `pull-recovery` “Never through a link,” “oshbx doesn't write what it can't keep”
      and “oshbx checks what comes from the sandbox” named “A path under .git.”
- [x] 5.4 Write the write: each file copied aside, signals ignored meanwhile, `git apply --check` then `git apply`,
      the files put back when the apply stops, the scratch folder kept when a copy stays,
      and the check of what oshbx wrote.
      Verify the scenarios of `pull-recovery` “oshbx puts back a write that stopped,” “Copies
      that oshbx can't put back,” “What oshbx puts back,” “Signals
      while oshbx writes the files,” “A pull at a session's exit” and “No write without a copy first,”
      and of `pull` “oshbx checks what it wrote.”
- [x] 5.5 Write what becomes of the commits.
      The code covers the bundle, the parked ref and its suffix, the fast-forward and its conditions, `--force`,
      and the refusal of a checkout that is not on top.
      Verify the scenarios of `pull` “The commits of the sandbox fast-forward the branch,” “A fast-forward leaves the
      staged changes in the working tree,” “Commits that can't fast-forward wait on a ref,” “The host keeps its
      commits,” “Not on top of the pushed commit,” “Forced pull” and “A stash stays in the sandbox,” and of
      `command-interface` “An option elsewhere.”
- [x] 5.6 Write the conflicts.
      The code covers the stages written into the index, the index left alone when it must be, the conflicts file,
      the check for conflicts pending, and the hints.
      Verify the scenarios of `pull-conflicts` “A clash in a file,” “Recording of conflicts,” “Unresolved conflicts
      block,” “Detection of a resolution,” “An index oshbx leaves alone” and “How to resolve a conflict.”
- [x] 5.7 Write the recovery.
      The code covers the pull marked as in progress and the next one going on from the `.host` ref,
      an index that oshbx can't write, and a state file that oshbx can't write before or after the merge.
      Verify the scenarios of `pull-recovery` “The next pull finishes an interrupted one,” “An unwritable index,” “The
      state file before the merge” and “The state file after the merge,” and of `sandbox-calls` “A name with control
      characters.”
- [x] 5.8 Write the end of a pull.
      It saves the state and anchors the tree in the sandbox, and stops the sandbox unless a session runs.
      Verify the scenarios of `pull` “The state after a pull” and of `sandbox-calls` “After a pull,” “A git gc
      after a push,” “A tree handed to a pull” and “A ref that oshbx can't write,”
      and of `sandbox-lifecycle` “Stop at the end” named “A failed pull.”
- [x] 5.9 Write the pull before a push, and the push that waits for unresolved conflicts.
      Verify the scenarios of `push` “A push pulls first” and “Emptying the state before the upload,”
      and of `pull-conflicts` “Unresolved conflicts block” named “Keeping the file goes in.”
- [x] 5.10 Write in the README how a pull works, the state folder and its files,
      the troubleshooting entries of the pull, and the limits.
      Verify `hk check --all` passes, and a case in `tests/pull.bats` finds in the entry point every command the
      troubleshooting section names.
- [x] 5.11 Make a repository in git's SHA-256 object format work like any other.
      The checkout oshbx makes takes the object format of the repository, and oshbx reads ids of both lengths,
      the null id of the index and the empty tree follow the form,
      and a pull refuses a checkout in another form. the null id of the index and the empty tree follow the form,
      and a pull refuses a checkout in another form.
      Verify the scenarios of `push` “A new checkout” named “A repository in the SHA-256 object format”
      and “A checkout in another object format”;
      of `pull` “A three-way merge in git's own way” named “A repository in the SHA-256 object format,”
      and “A checkout in another object format”;
      of `sandbox-lifecycle` “Discard saves the whole tree of an unknown sandbox” named “In the SHA-256 object format”,
      and that `tests/image.sh` runs the sandbox side for a repository in each form.

## 6. Extra checkouts and discard

- [x] 6.1 Write the extra checkouts.
      The code has the `checkouts` hooks, the checks of a line, the lock and the state file of each,
      the push of each after the project, `push_all_post`, and the pull of each.
      Verify every scenario of `extra-checkouts` but “A missing host checkout” and “No replacement
      while a host checkout is missing,” and the scenario of `plugin-api` “push_all_post.”
- [x] 6.2 Write the pull of an extra checkout whose host checkout no longer exists.
      It prints a warning, leaves the work in the sandbox and keeps the state file.
      Verify the scenario of `extra-checkouts` “A missing host checkout.”
- [x] 6.3 Write `keep_tree` and `discard`.
      Verify every scenario of `sandbox-lifecycle` from “Discard keeps a copy first” to “A discard
      that can't start the sandbox.”
- [x] 6.4 Write the extra checkouts in the README: the hook and the line it prints, together with the checks of a line.
      Verify `hk check --all` passes on it.

## 7. Setup and diagnose

- [x] 7.1 Write the profiles and `oshbx setup` in `lib/oshbx/setup.sh`: `profiles`, the stamp, the `secret` protocol,
      the import or the update of each profile, the providers, and the running sandboxes that confirm an update.
      Verify every scenario of `setup` but “An example to copy,” “Leaving the sandboxes of other tools alone”
      and “A plugin that declares a credential comes first,” and the scenario of `plugin-api` “Setup hooks.”
- [x] 7.2 Write `oshbx diagnose` in `lib/oshbx/diagnose.sh`: `link`, the links of the core, the pending image,
      the check that an agent is on, and the hooks.
      Verify every scenario of `diagnose`, and the scenario of `plugin-api` “The diagnose hook.”
- [x] 7.3 Add a provider profile to copy under `examples/profiles/`.
      Verify the scenario of `setup` “An example to copy,” and that `openshell profile lint -f` passes on the file.
- [x] 7.4 Write the sections on `oshbx setup` and `oshbx diagnose` in the README.
      Verify `hk check --all` passes on them,
      and the scenario of `sandbox-volumes` “Mounts go through the driver's configuration” named “The README.”

## 8. Bases, the image chain, and the policy

- [x] 8.1 Write `bases/alpine/`: a `Dockerfile` from `alpine` pinned by digest, with `bash`, `git`, `ca-certificates`,
      a passwd entry for uid 1000 whose shell is `/bin/bash`, `HOME=/sandbox`, `USER 1000`,
      the `/sandbox` skeleton and the XDG variables unset; and a `policy.yaml` with `version: 1`, Landlock required,
      `read_only` as `[/bin, /usr, /lib, /etc, /proc, /var/log, /dev/urandom]` on one line and `read_write`
      as `[/tmp, /dev/null]`.
      Verify hadolint and the policy lint pass,
      the scenarios of `sandbox-image` “Contents of a base”
      and “Unset XDG variables in a sandbox,” of `portability` “The image layers are POSIX sh”
      and of `sandbox-policy` “Landlock always on” pass, the chain builds on it with every agent and every plugin layer,
      and that `docker build` followed by
      `docker run --rm --network none <image> sh -c 'bash --version && git --version && echo $HOME'` prints `/sandbox`.
- [x] 8.2 Write the chain in `lib/oshbx/lifecycle.sh`.
      The code covers the stages in order, the hash of the inputs and the label,
      the base tagged by the hash of its files, the staging that follows links,
      each layer built with `--build-arg BASE=<tag>`, the removal of temporary tags, `oshbx-sandbox` at the end,
      and clear failures before the first build.
      Verify with the docker mock, through `oshbx rebuild`,
      the scenarios of `sandbox-image` “Agents then plugins,” “The next stage gets the tag,” “The inputs of an image,”
      “Rebuild on changed inputs,” “A separate hash for the base,” “Removal of temporary tags,” “Staging follows links,”
      “Checks before the first build” and “An image that doesn't build.”
- [x] 8.3 Write the checks after the build: the `USER` read and refused when it's not a number,
      `git --version` with no network, the `image_built` hooks, and the tag removed when a check fails.
      Verify the scenarios of `sandbox-image` “Checks before the first use” and “The user of the image,”
      and of `plugin-api` “The image check hook.”
- [x] 8.4 Write the volumes: the creation with the labels of OpenShell
      and the change of owner of a new persisted volume to the user of the image,
      as well as the mounts passed to the create.
      Verify the scenarios of `sandbox-volumes` “A persisted volume,” “An existing volume keeps its owner,” “Creation of
      a missing volume,” “The owner of a new persisted volume” and “A mounted volume.”
- [x] 8.5 Write the assembly of the policy.
      The code covers the static half and the fragments in order, the checks before the first build,
      the targets of the mounts without write access, and the lint before a create.
      Verify every scenario of `sandbox-policy` in `tests/sandbox-policy.bats`,
      and the scenario of `plugin-api` “Anatomy of an agent or plugin” named “Everything.”
- [x] 8.6 Write `rebuild` to the end: every stage built without the layer cache, then the sandbox created.
      It ends there.
      The agent run and the commit come with a session.
      Verify the scenarios of `sandbox-image` “Rebuild” and of `sandbox-lifecycle` “A repository with no commit.”
- [x] 8.7 Write in the README the sections on the image (the base, a layer, how to write one), on the policy
      (a fragment and its rules) and on the volumes.
      Verify `hk check --all` passes, and the scenarios of `sandbox-image` “Pinned by digest”
      and of `sandbox-volumes` “Mounts go through the driver's configuration” named “The created sandbox.”

## 9. Bringing a sandbox up to date

- [x] 9.1 Write the creation.
      The code covers one provider per profile, the volumes and the state file written first,
      then `sandbox create` with the image, the policy, the mounts and the annotation, and then the marker.
      Verify the scenarios of `sandbox-lifecycle` “The state file,” “Creation”
      and “A failed creation leaves nothing to stop.”
- [x] 9.2 Write the marker and the replacement.
      The marker comes from the layout, the image, a hash of the mounts, the policy, and the profiles.
      A differing marker means a pull and then a replacement.
      Work that oshbx hasn't pulled refuses it.
      Verify the scenarios of `sandbox-lifecycle` “The layout marker,” “Not replaced with unsynced work” and “A pull
      before a replacement,” and of `extra-checkouts` “No replacement while a host checkout is missing.”
- [x] 9.3 Write the step a session and `rebuild` share.
      The step covers the profiles as last set up and Docker there, the image built when its inputs changed,
      and a sandbox created, started, or replaced.
      Verify the scenarios of `sessions` “Bringing the sandbox up to date” through `oshbx rebuild`,
      and of `sandbox-volumes` “A changed set of volumes replaces the sandbox”
      and `sandbox-lifecycle` “One sandbox per repository.”
- [x] 9.4 Write `oshbx ls`: the name and the checkout, together with the agents with a session.
      Verify the scenario of `sandbox-lifecycle` “Listing sandboxes” named “Sandbox and checkout.”
- [x] 9.5 Write `oshbx halt`.
      It visits every sandbox of oshbx that is not Stopped, without a session and with its sync lock free,
      and waits for the gateway.
      Verify the scenarios of `sandbox-lifecycle` “Halt” named “Unused sandboxes” and “The gateway doesn't answer,”
      and of `setup` “Leaving the sandboxes of other tools alone.”

## 10. Sessions, and side by side

- [x] 10.1 Write the session: the locks, `session_pre` for the chosen agent and the plugins,
      the sandbox brought up to date, the push, the agent run in the directory the user named, the pull at exit,
      the exit status, and the sandbox stopped when a step fails.
      Verify the scenarios of `sessions` “The sequence of a session,” “Pull at exit”
      and “A failed start stops the sandbox”;
      of `plugin-api` “session_pre runs for the chosen agent alone” and “Variables for a hook”;
      of `command-interface` “An agent on the command line” and “Session exit status”,
      and of `configuration` “oshbx never writes there.”
- [x] 10.2 Write the session lock and `session_runs`:
      one session per agent and the four commands refused under a session, with `pull` alongside.
      Verify the scenarios of `sessions` “The session lock,” “One session per agent,” “Commands refused under a live
      session” and “oshbx pull runs alongside a session.”
- [x] 10.3 Write joining and leaving.
      A session that finds another pulls and checks that the sandbox is up to date.
      It then runs its agent without an upload.
      Each session pulls at its end, and the last one stops the sandbox.
      Verify the scenarios of `sessions` “Joining a running sandbox,” “A joining session never rebuilds
      or replaces,” “Leaving” and “Switching agents”;
      and of `sandbox-lifecycle` “Listing sandboxes” named “A session” and “Halt” named “One with a session”
      and “A sandbox under sync.”
- [x] 10.4 Write `tests/real.sh`: a scratch repository,
      a configuration folder of the script's own with the real profiles linked in and a stub agent, `oshbx rebuild`,
      `oshbx push`, the agent played through `openshell sandbox exec`, `oshbx pull`, the check, and the cleanup.
      Verify the scenario of `verification` “A run against a real gateway” named “It passes”:
      the script prints `real sandbox: ok` against the real gateway and removes every sandbox, volume,
      and state file it made.
- [x] 10.5 Extend `tests/real.sh` to two agents: a session of the first running, `oshbx <second>` joining,
      the edit of the first seen by the second, the first to quit leaving the sandbox up, and the last stopping it.
      Verify the scenario named “A second agent joins”: the script prints `real sandbox: ok` against the real gateway.
      This is the first check that two sessions can run in one sandbox.
- [x] 10.6 Write in the README the sections on sessions, on working side by side, on what sharing costs,
      and on the limits.
      Verify the scenarios of `sessions` “Agents aren't isolated from each other” and “No automatic sync,”
      and of `plugin-api` “No isolation between plugins.”

## 11. The plugins pass and skills

- [x] 11.1 Write `plugins/pass`: its `secret` hook and its README.
      Verify the scenarios of `bundled-plugins` “The credentials in pass” in `tests/bundled-plugins.bats`,
      and of `setup` “A plugin that declares a credential comes first.”
- [x] 11.2 Write `plugins/skills`: its `push_clean` and `push_post`, and its README.
      Verify the scenarios of `bundled-plugins` “The skills of the host” and “The host's skills
      and configuration go in through their plugins” named “Both plugins off.”

## 12. OpenCode, mise, and openspec

- [x] 12.1 Write `agents/opencode` without its layer: `plugin.sh`
      (the command registered, the two volumes persisted, `push_clean`, `push_post`, `image_built`),
      `network.yaml` and `README.md`.
      Verify the scenarios of `bundled-agents` “Layout of a bundled agent,” “The endpoints of OpenCode,” “OpenCode
      persists its sessions,” “What OpenCode removes,” “What OpenCode copies in,” “OpenCode checks its image” and “An
      agent's README.”
- [x] 12.2 Write `agents/opencode/image/`.
      Its `Dockerfile` has `ARG BASE` and `FROM ${BASE}`,
      then a `COPY` of `/usr/local/bin/opencode` from `ghcr.io/anomalyco/opencode` pinned by digest,
      an error with the name of the base when the binary doesn't exist for its libc,
      and the two files `opencode.jsonc` and `sandbox.AGENTS.md` under `/etc/opencode/`.
      Write those two files too.
      Verify the scenarios of `bundled-agents` “The OpenCode layer,” “The sandbox configuration of OpenCode,”
      “Instructions on how work returns,” “Instructions on what remains in the sandbox” and “Instructions on the limits
      of the agent”; of `sandbox-image` “A layer adds one thing” and “A layer builds on every base”, and that
      `docker run --rm --network none oshbx-sandbox opencode --version` runs once oshbx has built the chain.
- [x] 12.3 Write `plugins/mise`: its layer with `mise` and `/etc/profile.d/mise.sh`, `image_built`, `network.yaml`,
      the install after a push, the warning when the assembled policy contains none of its endpoints, and its README.
      Verify the scenarios of `bundled-plugins` “The mise layer,” “The tools of a repository”
      and “The endpoints of mise.”
- [x] 12.4 Write `plugins/openspec`: its layer with the `openspec` binary, the `checkouts` hook, `push_clean`,
      `push_post`, `push_all_post`, and its README.
      Verify the scenarios of `bundled-plugins` “The openspec layer,” “The store a repository declares,” “The openspec
      configuration goes in,” “A repository chooses its stores” and, with every bundled plugin written, “The README of a
      bundled plugin.”

## 13. The Claude agent

- [x] 13.1 Take from the documentation of Claude Code how to install its binary on each base.
      Note where it keeps its configuration and its state, and which endpoints it needs.
      Write it in the README of its agent, with its source.
      Verify the README states the three, and that the binary it names exists for glibc and for musl,
      or which base it doesn't support.
- [x] 13.2 Write `agents/claude` with the layout of OpenCode.
      Verify the scenarios of `bundled-agents` “The Claude Code agent,” “Claude Code follows its documentation”
      and “Both agents run on the base” named “Alpine,” of `sandbox-image` “Agents then plugins”,
      and that `docker run --rm --network none oshbx-sandbox claude --version` runs once oshbx has built the chain.
- [x] 13.3 Run the sandbox side under ash.
      Verify the scenario of `portability` “Ash”:
      `tests/image.sh` parses the text of `sandbox.sh` with `sh -n` in the alpine image and runs it there;
      and one command runs through `rsh` in a sandbox made from that image, in `tests/real.sh`.

## 14. Final checks

- [x] 14.1 Run `hk check --all` and `bats --recursive --print-output-on-failure tests` on a clean tree.
      Verify the scenarios of `verification` “One lint command,” “The lint steps,” “The test suite,” “Every external
      tool is a mock,” “The tests leave the files of the developer alone” and “A test chooses what's on,” and that every
      scenario under `specs/` has a case under `tests/`.
- [x] 14.2 Read the README against the tool in a scratch repository.
      Verify each command it shows runs as written,
      and that of `configuration` “Locations resolve through the XDG variables” holds
      for every location the README names.

## Workflow follow-up

- Archive the change once the tasks are complete, with `openspec archive oshbx-core`.
  That creates the twenty specifications under `openspec/specs/`.
