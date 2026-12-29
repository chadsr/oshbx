# oshbx issues

Open at 32f2b74.
Paths are relative to the checkout.
"Checked by a run" means against the mock `openshell` of the test suite, in a temporary `HOME`.

## Issues

1. **A stash, or a commit on a branch the agent left, is dropped with its sandbox, without a word.**
   The bundle contains the working tree and `HEAD` alone
   (`lib/oshbx/sandbox.sh:157`, `:163`), and `unsynced` (`lib/oshbx/lifecycle.sh:166`) compares the same two.
   After a stash, or a commit on a side branch with the start branch checked out again,
   `oshbx pull` says "nothing to pull."
   `prune`, `rebuild` or a replacement then deletes the sandbox, stash and all.
   The limit is in `openspec/specs/pull/spec.md:327`,
   and the harness tells the agent (`openspec/specs/bundled-harnesses/spec.md:150`); no page of `docs/src` has it,
   and no command warns.
   Checked by a run.
   Fix: a line in `docs/src/sync.md`, and a WARNING from `pull_tree` when the sandbox has a stash
   or a ref past the pushed commit.

2. **`oshbx discard` keeps the tree and drops the agent's commits.**
   `keep_tree` (`lib/oshbx/pull.sh:942-963`) fetches the bundle,
   then points `refs/oshbx-sync/<sandbox>.discarded-<time>` at the tree of the working tree (`:961`).
   The commits are never read.
   Checked by a run: the ref is a tree, and `git log --all` misses the agent's commit.
   The messages at `:5`, `:472` and `:669` promise more.
   They say `oshbx discard` saves what the sandbox has under a ref.
   Fix: point the ref at the bundle's commit, and keep the tree as the fallback.

3. **A pull that fast-forwards moves the HEAD of a stopped rebase.**
   `lib/oshbx/pull.sh:838-841` guards `git reset -q "$tip"` with `MERGE_HEAD`,
   `CHERRY_PICK_HEAD` and `REVERT_HEAD` alone.
   `index_free` (`:388`) knows `REBASE_HEAD`, but runs after it.
   A session started in a rebase stopped at `edit` records `branch0=HEAD`.
   The guard passes.
   Checked by a run: the pull prints "fast-forward HEAD to <the agent's commit>," `REBASE_HEAD` stays,
   and an amend rewrites the agent's commit.
   Fix: add `REBASE_HEAD` to the guard.

4. **The merge hint of a pull that didn't fast-forward collides with the edits it applied.**
   `lib/oshbx/pull.sh:844-846` applies the commits uncommitted and prints `git merge refs/oshbx-sync/<sandbox>`,
   which stops with "local changes ... would be overwritten."
   Checked by a run.
   Fix: "after `git stash`."

5. **`docker-mcp` is open by default.**
   The bundled profile (`plugins/docker-mcp/profile.yaml`) has no `rules` and no `deny_rules`.
   It lets every method through.
   Its credential is `required: false`: without a token, `oshbx setup` succeeds with the placeholder,
   and the MCP calls fail later.
   `oshbx plugins enable docker-mcp`, with the bundled profile, hands the agent the gateway's management tools
   (`mcp-add`, `mcp-activate-profile`, …).
   The agent keeps them until a user writes the deny drop-in of `docs/src/plugins/docker-mcp.md:105-137`
   (CAUTION at `:155`).
   Fix: add `rules` that deny by default, and say so at `plugins enable`.

6. **A profile can be tightened only by a copy of the plugin.**
   Drop-ins contain conf lines, sandbox functions and network rules (`docs/src/writing-a-plugin.md:259-263`),
   never a field of `profile.yaml`: `rules`, `deny_rules`, `allowed_ips`, `allow_all_known_mcp_methods`.
   A directory with the name of a bundled plugin replaces it whole (`docs/src/plugins/docker-mcp.md:139-153`).
   The copy stops following upstream and needs trust.
   Fix: a profile drop-in, or a copy that replaces single files.

7. **Deny rules fail open when the profile moves.**
   A `*.yaml` drop-in repeats host, port, path, protocol, enforcement, revisions and binaries of the profile.
   `docs/src/plugins/docker-mcp.md:132-135` says "a change of the profile needs a change of the entry,"
   and `network_fragments` (`lib/oshbx/lifecycle.sh:306-314`) only concatenates.
   Checked by a run: an entry with `port: 8812` passes `openshell policy lint`.
   A release that moves the endpoint or adds a binary leaves every tool open, and `oshbx diagnose` says nothing.
   Fix: tie a deny entry to its profile by id, or let `diagnose` compare the two.

8. **Drop-ins change a bundled plugin with no trust question.**
   `trust_check` skips every bundled plugin (`lib/oshbx/plugin.sh:752`),
   and a trust record covers the `.d/` of a plugin of the configuration folder alone (`:614`).
   `docker-mcp.d/*.conf` can add `mount`, `copy`, `persist`, `instruct` and `diagnose`
   (a URL the host curls, any private address, `:421-441`).
   `*.yaml` adds endpoints and rules, and `oshbx plugins` shows a bundled plugin with drop-ins as `trusted`,
   with no record under `<state>/trust`.
   Fix: a bundled plugin with a drop-in gets a trust record of its own.

9. **Trust hashes the data a layer copies.**
   `plugin_files` (`lib/oshbx/plugin.sh:606-615`) hashes every file under `image/`, through links (`find -L`, `:612`).
   Checked by a run: one line appended to a linked `image/data.txt` flips the plugin to `changed`,
   and `oshbx diagnose` stops.
   A lock file that a bot bumps, or a config file reached through a link,
   stops every command until an interactive `enable`.
   Fix: hash what runs or configures (`plugin.conf`, `plugin.sh`, `sandbox.sh`, `profile.yaml`, `network.yaml`,
   `image/Dockerfile`), or a conf line that leaves named inputs out.

10. **`plugins enable` takes a `plugin.sh` that fails to load, and never mentions `disable`.**
    The plugin is enabled and listed `trusted`.
    Every command but `plugins` then ends with bash's error, or with nothing for a `false` at top level
    (`lib/oshbx/plugin.sh:22`, no `sh -n`).
    No line names `disable`.
    Checked by a run.
    Fix: `sh -n` before `enable` writes, or name `disable`.

11. **You cannot move on from the layout before #48.**
    `oshbx:109` (`SANDBOX_NAME_PATTERN`), `lib/oshbx/sync.sh:517` and `:654` skip every other name,
    and only old images are pruned (`lib/oshbx/compute_driver.sh`).
    `oshbx ls` and `oshbx setup` still list or wait on the old sandboxes
    (`oshbx:410`, `lib/oshbx/setup.sh:274`),
    but `prune`, `prune --state` and `pull` skip them, and their volumes and state files stay.
    A session still on the old script cannot be pulled by the new one.
    The old layout leaves `~/.config/oshbx/agents/`, a link per plugin and copies in `~/.config/openshell/profiles/`.
    The copies die as "two profiles have the id."
    A leftover directory shows up as a plugin in `oshbx plugins`.
    No doc mentions the old layout, and `LAYOUT` (`oshbx:106`) is only a marker.
    Fix: a one-time cleanup command, or a note in `docs/src/install.md`.

12. **`oshbx halt` needs a boot hook that oshbx neither bundles nor checks.**
    `docs/src/commands.md:93` asks for a systemd unit or a LaunchAgent, `docs/src/uninstall.md:48` expects one to exist,
    and `oshbx diagnose` has no line for it.
    Fix: bundle the unit and the agent, or print them.
    Check for one in `diagnose`.

13. **The bash completion still prints an error on TAB.**
    `completions/oshbx.bash:108` prints `bash: before: bad array subscript`; the words are offered again,
    and `tests/shell-completion.bats:34` hides the message with `2>/dev/null`.

14. **The `docker-mcp` diagnose probe asks loopback, and its profile expects docker0.**
    `plugins/docker-mcp/plugin.conf:5` curls `http://127.0.0.1:8811/health`,
    so a gateway bound to docker0 alone gets a FAIL.
    A conf drop-in retargets the probe.
    Checked by a run.
    Fix: probe the address a sandbox uses, or make it a note.

15. **A config folder outside the home directory makes the bundled `opencode` plugin refuse to load.**
    `plugins/opencode/plugin.conf:7` copies `${XDG_CONFIG_HOME:-$HOME/.config}/opencode`,
    and `conf_copy_src` lets a copy read a directory below `$HOME` alone (`lib/oshbx/plugin.sh:470-487`).
    Checked by a run with `XDG_CONFIG_HOME` below `/tmp`.
    It says "a copy may read a directory below the home directory alone:
    ... run 'oshbx plugins disable opencode' to turn it off."
    XDG allows such a folder, and the remedy turns off the harness.
    Fix: a copy may read below `$XDG_CONFIG_HOME` too.

16. **A drop-in cannot add to the image.**
    `plugins/<name>.d/` takes `*.conf`, sandbox functions and network rules alone
    (`docs/src/writing-a-plugin.md:259-263`, `:291-293`).
    A package, an `ENV` line or a file for the image needs a plugin of the configuration folder.
    Fix: `image/` drop-ins, or a conf line that names files to copy in.

17. **Network rules that belong to no plugin have no home but a plugin.**
    A `*.yaml` drop-in hangs off one plugin
    (`dropin_orphans`, `lib/oshbx/plugin.sh:174-191`), and `~/.config/openshell/profiles/` is for OpenShell profiles.
    Rules for hosts that no plugin serves need a plugin of their own.
    Fix: `plugins.d/*.yaml`, read after every plugin.

18. **A credential cannot come from a file without host code.**
    The `credential` hook is a host hook, which no drop-in holds (`docs/src/writing-a-plugin.md:291-293`),
    and the bundled `pass` reads `openshell/<VAR>` alone.
    Fix: `credential file PATH` in `plugin.conf`.

19. **`oshbx setup` exits 0 but prints `ERROR: no credential plugin is on`** when no credential plugin is on
    and the credential is optional.
    `credential` prints the line and returns 1 (`lib/oshbx/setup.sh:165-168`), and 1 means "none,"
    which goes on (`:249-254`).
    Checked by a run.

20. **A hook that handles its own failure under `set +e` gets a false `ERROR: the ... hook of NAME failed`, and the
    command goes on** (`oshbx:147`).
    Checked by a run.

21. **Completion is manual for a tarball install, and unchecked.**
    `docs/src/install.md:72-86` gives three hand-written lines,
    `oshbx diagnose` does not check that `oshbx <TAB>` works,
    and the removal line (`docs/src/install.md:66`) removes the fish file alone.
    Fix: `oshbx completion --install`, or a `diagnose` line.

22. **The table of `oshbx ls` has no header and no order.**
    `list_sandboxes` (`oshbx:408-424`) prints tab-separated rows in the order of the gateway,
    with a trailing tab on a row without a harness, and without a header row.
    Fix: a header and sorted rows, or columns for the terminal and `--tsv` for scripts.

## Nits

- `oshbx pul` prints the first usage line twice: `usage()` prints the line it is given and then every line again
  (`oshbx:46-53`, called with `${USAGE[0]}` at `:596`).
- `forget_state` never removes `<sandbox>.sync.lock` once a prune forgets a sandbox
  (`lib/oshbx/sync.sh:474-478`, and `oshbx:304-307` sweeps session locks alone).
  Checked by a run.
- `oshbx diagnose` before the first `oshbx setup` prints a shell error before its line about profiles:
  `lib/oshbx/setup.sh: line 117: .../oshbx-sync/profiles.sha256: No such file or directory`.
  `diagnose.sh:56` calls `profiles_stale` without the check that `lifecycle.sh:487` makes.
  Checked by a run.
- With no credential plugin on, the hint names `keychain-macos` first on Linux
  (`lib/oshbx/plugin.sh:1101-1107`, `lib/oshbx/setup.sh:207-211`).
  Checked by a run.
- At `plugins enable`, a refused conf line ends with "run 'oshbx plugins disable odd' to turn it off" for a plugin
  that was never on (`lib/oshbx/plugin.sh:208-211`, via `:916-917`).
  Checked by a run.
- `lib/oshbx/pull.sh:761` prints a command to paste with `-- <file>` where a path goes.
- `oshbx plugins` grows to about 130 columns with a plugin of the configuration folder: `FROM` holds the whole path
  (`lib/oshbx/plugin.sh:789-792`, `:820`, `:841-843`).
- `plugins=` is one line however many plugins are on: fourteen make 148 columns
  (`config_set`, `lib/oshbx/plugin.sh:956`).
- `plugins/opencode/plugin.conf:7` copies five entries of the host config into the sandbox at each push.
  `docs/src/plugins/opencode.md` could say that a key written inline in one of them goes along.
- `copy_diff` names `README.md` among the files that differ from a bundled plugin (`lib/oshbx/plugin.sh:668-675`),
  and oshbx doesn't read a README.
- `docs/src/commands.md:18` says `oshbx discard` "Remove the sandbox."
  By design it keeps the tree, forgets the state
  and stops the sandbox (`openspec/specs/sandbox-lifecycle/spec.md:344-350`).
- A pull that fast-forwards unstages what the host had staged, by design (`openspec/specs/pull/spec.md:195-203`),
  but the line at `lib/oshbx/pull.sh:842` and `docs/src/sync.md:108-110` don't say it.
- `oshbx ls` without a gateway prints the error of the CLI and then "ERROR: the OpenShell gateway does not answer"
  (`oshbx:413`, `:433`, `lib/oshbx/sync.sh:505`), where `diagnose` has the remedy.
- `oshbx ls` prints the names and annotations the gateway gives without `clean` (`oshbx:410`, `:422`).
- A `filter.*.clean` of the checkout still runs in the git calls of the sandbox:
  `lib/oshbx/sandbox.sh:5-7` turns off hooks and fsmonitor alone.
  Same uid, so no boundary.
  It only times the pull.
- The helpers of the core have short names
  (`pick`, `state`, `clean`, `version`, `up`, `down`),
  in one shell with the plugins (`oshbx:158`, `:162`, `:207`, `:259`, `:330`, `:336`).
