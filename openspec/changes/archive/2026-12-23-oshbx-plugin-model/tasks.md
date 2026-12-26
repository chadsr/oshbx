# Tasks

## 1. The conf reader, drop-ins and the load order

- [x] 1.1 Add `conf_expand` to `lib/oshbx/plugin.sh`: it expands `$NAME`, `${NAME}` and `${NAME:-default}`,
  with a `~` at the start of the value and of the default, with parameter expansion and never `eval`;
  a variable that isn't set gives an empty value; `$$` is a literal `$`;
  a `$` in another form stops oshbx and prints the value and the variable, or says that a value isn't quoted.
  A quote and a backtick are characters.
  Verify: the scenarios of `Values the conf expands`
  (`A directory that moved`, `A blank where a path is`, `An apostrophe`, `A literal dollar`, `A value in quotes`)
  pass in `tests/plugin-api.bats`.
- [x] 1.2 Add `conf_load FILE` and call it from `load_plugin` for the `plugin.conf` of a plugin and then
  for each `*.conf` drop-in of its drop-in directory: there is no format line and no version line
  (the first line that isn't blank and isn't a comment is a line of a key. an unknown key still stops oshbx with the key
  named); a line whose first non-blank character is `#` is a comment and a `#` elsewhere is a character; the keys of
  `The keys of the conf` with their arity, `driver` and `check_image` with their value like every key, `description`,
  `harness` and `driver` once at most; a missing value or an extra word stops oshbx naming the plugin, the file and the
  line; a path of `persist`, `cache`, `copy` and `mount` is absolute and canonical (a segment isn't `.` or `..`, and the
  path has no empty segment and no trailing slash) and an `ENTRY` of `copy` is a name alone.
  `persist` and `cache` give a directory below `/sandbox` and never `/sandbox`.
  A directory isn't kept twice (the second stop gives both plugins), isn't both persisted and cached,
  and isn't in another kept directory, in a directory a conf mounts, or one that contains a mounted directory
  (the stop gives the lines).
  a `driver` name matches `^[a-z][a-z0-9-]*$` and a harness has no `driver` line;
  a `copy` source is resolved through a link in its path
  (`cd -P`)
  and then follows `What a copy may read`,
  which refuses the configuration folder of OpenShell at `${XDG_CONFIG_HOME:-$HOME/.config}/openshell` and a directory
  that contains a refused one (the stop gives the line, the source as resolved,
  the drop-in and `oshbx plugins disable NAME`), and its destination is below `/sandbox`;
  a `diagnose` URL is `http` or `https` at a literal address that is loopback, private, link-local or unique-local;
  `clean` and `after_push` name a function `oshbx_FN` that the plugin's `sandbox.sh`
  or a `*.sh` drop-in of its drop-in directory defines, where `FN` is the plugin's name
  (`-` as `_`) or that name, `_` and more.
  An `instruct` text contains no `'''` and no control character but tab.
  The lines of a key that repeats go into `OSHBX_CLEAN`, `OSHBX_AFTER_PUSH`, `OSHBX_CHECK_IMAGE`, `OSHBX_DIAGNOSE`,
  `OSHBX_INSTRUCT` and `OSHBX_COPY`, in load order.
  Verify: the scenarios of `The conf is data`
  (`Nothing of it runs`, `A hash in a sentence`, `A conf without a preamble`, `A conf that is refused`),
  `The keys of the conf`, `The lines of a key that repeats`, `A line the conf refuses`
  (A key alone),
  `A driver line`, `A path of the conf`, `Directories that overlap`, `What a copy may read`
  (`A directory that contains one`, `A link to a secret store`, `The configuration of OpenShell`,
  `What the refusal names`), `A diagnose URL` (An address on the internet), `Commands in the sandbox`
  (`A function of another plugin`, `A name that starts like the plugin`, `Without the function`)
  and `Instruction lines` (Three quotes) pass in `tests/plugin-api.bats`.
- [x] 1.3 Test helpers and fixtures: `stub_harness` writes a `plugin.conf`; add `write_conf NAME`
  (the conf on stdin)
  and `write_drop_in NAME FILE` (the drop-in on stdin);
  move every line with which a fixture declares through `plugin.sh`
  (`oshbx_harness`, `oshbx_persist`, `oshbx_mount`, `oshbx_driver`)
  to a conf, in `tests/test_helper.bash`, `plugin-api`, `sandbox-volumes`, `sandbox-lifecycle`, `command-interface`,
  `sandbox-policy`, `bundled-plugins`, `bundled-harnesses`, `configuration` and `shell-completion`.
  Verify: `grep -rE 'oshbx_(harness|persist|mount|driver)\b' tests` finds nothing,
  and `bats --recursive --print-output-on-failure tests` passes.
- [x] 1.4 Load order: `plugins_enabled` prints the bundled plugins first, then those that load from the configuration folder
  (a replacement of a bundled plugin counts as the configuration folder's),
  in name order within each, so that hooks, lines and image layers follow.
  Verify: the scenarios of `Hooks run in name order`
  (`Its own plugin`, `One from the configuration folder`)
  pass in `tests/plugin-api.bats`, and `The chain of layers` passes in `tests/sandbox-image.bats`.
- [x] 1.5 Make `plugin.sh` hold hooks alone: the four declaration functions
  (`oshbx_harness`, `oshbx_driver`, `oshbx_mount`, `oshbx_persist`)
  are removed, so a `plugin.sh` that still calls one fails with bash's own `command not found`.
  `OSHBX_HARNESS_CMD`, `OSHBX_DRIVER`, `COMPUTE_DRIVER`, `OSHBX_MOUNTS`, `OSHBX_MOUNT_BY`, `OSHBX_PERSIST`,
  `OSHBX_PERSIST_BY` and the new `OSHBX_CACHE`, `OSHBX_CACHE_BY` fill from the conf;
  the binding of `<plugin>_driver_<hook>` to `compute_driver_<hook>` moves into `load_plugin`;
  `load_plugins` stops naming the two when two plugins that are on carry a `driver` line
  and says to run `oshbx plugins disable NAME`; `plugin_group` tells a harness by the `harness` line of the conf alone;
  the file check of `load_plugin` takes its list from `plugin_files` (2.1);
  a plugin without `plugin.sh` loads and nothing of its own runs; `plugin.sh` is sourced for no command among `ls`,
  `halt`, `plugins`, `help`, `-v` and `completion`.
  Verify: the scenarios of `The plugin file holds hooks alone`
  (A plugin without one, `ls` and `halt` skip it),
  `A harness registers its command`, `A named compute driver`, `A driver line`
  (Two on),
  `Groups` and `Anatomy of a plugin` pass in `tests/plugin-api.bats` and `tests/configuration.bats`,
  and the mount tests of `tests/sandbox-volumes.bats` pass with a `mount` line.
- [x] 1.6 Drop-in directories: `plugins/<name>.d/` of the configuration folder is read for the plugin of
  that name in effect, when it's on: its drop-ins are regular files named `*.conf`, `*.sh`
  or `*.yaml`, in name order (`LC_ALL=C`); a name that starts with `.` or `#`, or ends with `~`, is ignored,
  and anything else stops oshbx naming the plugin, the directory and the file, with where such a file goes
  (a drop-in ends in `.conf`, `.sh` or `.yaml`);
  a `*.conf` goes through `conf_load` after the conf, where a line adds, `harness` and `driver` stop oshbx
  (a drop-in never changes what the plugin is),
  a key that may repeat and is alone on a line resets its array,
  `network` alone sets `OSHBX_NETWORK_RESET` for the plugin (5.17), and `clean`,
  `after_push` or `check_image` alone stops oshbx, which says to write the line to run instead;
  a `*.sh` goes through `sh -n` while the plugins load, and a syntax error stops oshbx naming the plugin,
  the drop-in and what `sh` said; a `.d` whose name is no plugin warns once, naming the directory and the fix
  (rename it to `<plugin>.d` or remove it).
  Verify: the scenarios of `A drop-in directory`
  (`A file that is no drop-in`, `A plugin that is off`, `A name that starts with a dot`, `A directory in it`),
  `A drop-in directory that names no plugin` (A name that is no plugin) and `A conf drop-in`
  (`A line added`, `A key reset`, `A key that says what the plugin is`, `The network rules reset`,
  `The order of the drop-ins`), `A drop-in can't take away what runs`
  (A key that runs something)
  and `A sandbox drop-in` (A drop-in that doesn't parse) pass in `tests/plugin-api.bats`, and `With drop-ins`,
  `A directory that is no plugin` and `A directory that names no plugin` pass in `tests/configuration.bats`.
- [x] 1.7 Sandbox drop-ins: `sandbox_text` sends, for each plugin, its `*.sh` drop-ins after its `sandbox.sh`,
  in name order, so a function defined again replaces the one before; they take the lint of `sandbox.sh`
  (shellcheck as busybox ash, `sh -n`),
  are checked with `sh -n` while the plugins load, and their functions are named `oshbx_<name>_*`.
  Verify: the scenarios of `A sandbox drop-in` pass in `tests/plugin-api.bats`,
  and `A stream to a file` still passes in `tests/sandbox-calls.bats`.
- [x] 1.8 The instructions file: `chain_stages` writes `oshbx-instructions.md` into the staging directory of the layer of
  every plugin with a `harness` line: for each plugin with `instruct` lines, the heading `## <plugin>`, a blank line,
  its lines and a blank one.
  The file is empty when no plugin has a line.
  It's written before the staging directory is hashed, so `oshbx.inputs` covers it.
  When plugins that are on have `instruct` lines and no layer of a harness is staged
  (`from=`, `template=`, or a harness without `image/`),
  oshbx warns once that no agent gets the lines, saying what skips the layer,
  the file of that harness on the host where such lines go
  (for OpenCode, `/home/me/.config/opencode/AGENTS.md`)
  and the drop-in that would end them (`<name>.d/10-no-instruct.conf` with `instruct` alone).
  Verify: the scenarios of `Instruction lines` pass in `tests/plugin-api.bats`
  (the staged file with a line, and empty without one),
  and `A line changed`, `Without a harness layer` and `Lines that reach no agent` pass in `tests/sandbox-image.bats`.
- [x] 1.9 The completion scripts in `completions/`: the bash script tests `${#before[@]}` before it reads the last word;
  the three scripts tell a harness by the `harness` line of its `plugin.conf`
  and take its description from the `description` line; `discard --state` is offered as a directory word;
  after `plugins enable` they offer `--yes` at the first place alone and the plugins that are off
  (they hash nothing);
  after `disable` those that are on; every plugin after `wants`; every plugin of the group after `GROUP default`;
  the text of `plugins` says that it lists, enables and disables the plugins,
  the one of `wants` that shows what a plugin is there for,
  the one of `discard` that it forgets the sandbox and keeps its tree, and `--state` that what was saved goes too.
  Verify: the scenarios of `The words offered`
  (incl. `The plugins that are off`, `The plugins that are on`, `A harness with its description`,
  `The plugins for wants`), `A directory word`
  (The word after discard),
  `A word that takes none`, `The help text of the commands`
  (The state option in zsh and fish)
  and `The completion scripts` pass in `tests/shell-completion.bats` under bash, zsh and fish,
  each part skipping where its shell isn't installed.
- [x] 1.10 `docs/src/writing-a-plugin.md` describes the conf: the six files of a plugin, the keys and their grammar
  (no format line, no version line),
  what a value expands to, what the conf refuses, that `plugin.sh` holds hooks alone,
  that a plugin without `plugin.sh` doesn't run code of its own on the host,
  that a `driver` line runs a command there and that a layer builds on the daemon of the host; a section `Drop-ins`
  (the three kinds of drop-in, the reset, the network rules,
  that a drop-in never changes what the plugin is and can't take away what runs, what can't be one and why);
  `instruct` and how each bundled harness delivers it; and a section `Ownership`
  (a plugin adds and never edits a file another plugin owns; a change of a user's is a drop-in or a plugin of their own;
  nobody edits the directory of a released plugin).
  Verify: the example plugin of the page, copied into the configuration folder of a scratch `HOME`,
  is listed as a harness by `oshbx plugins`, its drop-in changes what `oshbx plugins` prints for it,
  and `hk check --all` passes on the page.

## 2. Trust

- [x] 2.1 Add `plugin_files DIR DROPIN`, which prints the files of a plugin that oshbx reads
  (`plugin.conf`, `plugin.sh`, `sandbox.sh`, `profile.yaml`, `network.yaml` and every file under `image/`,
  then every drop-in of the drop-in directory as `.d/<file>`, sorted), and `plugin_wants DIR NAME`:
  the name and its description when the plugin has a conf,
  then each line of the conf and of its conf drop-ins as written with what it expands to when that differs
  and `host command NAME` after a `driver` line, then one line per file of `plugin_files`:
  `profile <id>` and `mcp: every tool` when the profile allows every MCP method, `network rules of PATH`,
  with the path of the file, for a `network.yaml` and for each `*.yaml` drop-in,
  `layer <file>` for each file under `image/`,
  `sandbox <function>` for each `oshbx_*` function of a `sandbox.sh` or of a `*.sh` drop-in,
  `host code` for a `plugin.sh`, and `file <name>` for a kind it doesn't know; read with `grep` and `awk`,
  never by sourcing, and no line per host.
  Verify: the scenarios of `The wants of a plugin`
  (`A harness`, `A driver`, `The gateway`, `A drop-in`, `A plugin without a conf`)
  and `How the wants begin` (A plugin without a conf) pass in a new `tests/plugin-trust.bats`.
- [x] 2.2 Record trust in `STATE_DIR/trust/NAME` with `trust_record NAME`
  (the wants shown, a separator, one `sha256sum` line per file `plugin_files` names),
  for a plugin of the configuration folder alone, and remove it with `trust_forget NAME`.
  The trust functions read `OSHBX_ROOT`, `OSHBX_CFG`, `STATE_DIR` and `sha256sum` and nothing else.
  Add `trust NAME...` to `tests/test_helper.bash` and to `integration/gateway/test_helper.bash`:
  a subshell with those three variables set sources `lib/oshbx/plugin.sh` and calls `trust_record`;
  `config_plugins` ends by calling it for every name it leaves on that loads from the configuration folder,
  and so does `world()` of the integration helper, which writes its `plugins=` line by hand.
  A bundled plugin doesn't get a record.
  Verify: the scenarios of `The trust is recorded`
  (`A file changed`, `A drop-in changed`, `A file oshbx doesn't read`)
  pass, and the suite still passes with the check of 2.3 not yet there.
- [x] 2.3 Check the trust when the plugins load, in two passes:
  `load_plugins` reads the conf and checks every plugin of the configuration folder that is on
  before it sources any `plugin.sh`; a plugin without a record, or with a hash that differs,
  stops the command with one line, `oshbx plugins enable` with every name that failed,
  and `oshbx plugins disable NAME` to turn one off,
  followed per plugin by the wants lines added (`+`) and removed (`-`) since the record and the files that changed,
  are missing or were added.
  It never asks.
  A bundled plugin is never checked.
  `ls`, `halt`, `plugins`, `help`, `-v` and `completion` don't read a conf at all.
  Verify: the scenarios of `A command stops on a plugin that isn't trusted` pass
  (`Several at once`, `A bundled plugin updated among them`),
  those six commands still run with an untrusted plugin on, and the suite passes.
- [x] 2.4 `oshbx plugins enable [--yes] NAME...`: it loads each conf and refuses a broken one before any question;
  a bundled plugin is turned on without a question; a plugin of the configuration folder gets its wants printed,
  with the drop-ins of its drop-in directory,
  and `replaces the bundled NAME` with the lines of `diff -rq` when a bundled one has the name,
  then the question `Turn NAME on? [y/N]` on stdin; `y` or `yes` answers yes and anything else no,
  with no answer where no one can answer
  (oshbx then names `oshbx plugins enable --yes NAME`);
  several names are asked one by one and a refusal stops nothing else;
  each plugin agreed on is recorded before `config` is written once with the names agreed on,
  and a state folder that can't be written stops before `config` changes, naming the cause.
  A plugin the user refuses stays as it was, off or on, and oshbx says, for one that stays on,
  `oshbx plugins disable NAME`.
  The command exits with status 1.
  `--yes` answers yes; it goes before the names and nowhere else, and the usage names `plugins enable --yes`.
  A plugin that is on and matches its record, or a bundled one, says `on already`;
  a name that is a word of the plugins command
  (`enable`, `disable`, `wants`, `harness`, `credential`, `default`) is refused as a plugin name.
  Verify: the scenarios of `Enable asks`
  (A plugin turned on, A bundled plugin, A script, A plugin oshbx refuses, A copy of a bundled plugin,
  A plugin with drop-ins), `The answer` (Answered with yes, Several names), `A plugin the user refuses`
  (`Refused while off`, `Refused while on`, `No answer`),
  `The record comes first` (A state folder that can't be written), `A plugin that is on and changed`
  (`Changed while on`, `Trusted already`)
  and `A name that is a word of the command`
  (A word of the command)
  pass in `tests/plugin-trust.bats` and `tests/configuration.bats`, and `Where each option goes`,
  `The option of enable` and `The option somewhere else` pass in `tests/command-interface.bats`.
- [x] 2.5 `oshbx plugins disable NAME` removes the record of NAME.
      Verify: `Turned off` passes.
- [x] 2.6 `oshbx plugins wants NAME...` prints the wants of each plugin it is given, on or off, bundled or not,
  and asks nothing. it exits with status 0, and with status 1 for a name that is no plugin or a plugin oshbx refuses;
  for a copy of a bundled plugin it lists the files that differ from the bundled one.
  Verify: `The wants on demand` (Shown on demand, An unknown name, A copy of a bundled plugin) passes in
  `tests/plugin-trust.bats`, `The wants of plugins` in `tests/command-interface.bats` and `The plugins for wants` in
  `tests/shell-completion.bats`.
- [x] 2.7 Docs: `docs/src/writing-a-plugin.md` gets a section on trust
  (a bundled plugin is trusted with oshbx; a plugin of the configuration folder asks at `enable`, is recorded,
  and is asked again when it changes; `oshbx plugins wants`; `--yes` for scripts; the stop that gives what changed);
  `docs/src/configuration.md` and the README say the same,
  and that a copy of the configuration folder on another machine asks once for each plugin of the folder that is on;
  `README.md` and `docs/src/quick-start.md` name the command as `oshbx plugins enable NAME...`
  where they print it without a name.
  Verify: `hk check --all` passes, and the commands the pages name run as written.

## 3. Commands and copies from the conf

- [x] 3.1 Run the `clean` lines in `lib/oshbx/sync.sh` where `push_clean` runs: right after the upload,
  plugin by plugin in load order, the `push_clean` hook of each plugin and then its `clean` lines, as `rsh FN`;
  a failure stops the push with an error that says to run the command again or `oshbx plugins disable NAME`.
  Verify: `The removal fails` and the scenarios of `Removals come before installs` pass in `tests/plugin-api.bats`.
- [x] 3.2 Run the `copy` lines where `push_post` runs: plugin by plugin in load order, the `push_post` hook of each plugin,
  then its `copy` lines, through `oshbx_copy_in`;
  the entries are staged under a directory named after `SANDBOXDIR` and uploaded to the parent of `SANDBOXDIR`,
  so that they go to `SANDBOXDIR`, and every entry of HOSTDIR is staged when the line gives none;
  a missing HOSTDIR warns that the sandbox runs without it and the push goes on.
  Verify: the scenarios of `A copy of the host` pass
  (`Two entries`, `The whole directory`, `A directory into the one of its name`, `Without the directory`).
- [x] 3.3 Run the `after_push` lines of each plugin after its `copy` lines,
  with the arguments expanded by `conf_expand` at that moment; a failure prints what the sandbox said, warns,
  and goes on.
  Verify: `The tools of a repository`, `Several commands` and `The tools don't install` pass,
  and `A hook after a copy` passes in `tests/plugin-api.bats`.
- [x] 3.4 Run the `check_image` lines in `lib/oshbx/lifecycle.sh` after the `image_built` hooks:
  `CMD --version` through `oshbx_runs`.
  Verify: `Checks before the first use` and `The image check hook`
  (A check of a conf, A check that fails) pass in `tests/sandbox-image.bats` and `tests/plugin-api.bats`.
- [x] 3.5 Run the `diagnose` lines in `lib/oshbx/diagnose.sh` after the hooks: the URL gives an HTTP response or not;
  oshbx prints `ok NAME` or `FAIL NAME: remedy` with the remedy made of TEXT and of the way to turn the plugin off,
  and sets the failure.
  Verify: `The link is up`, `The link is down` and `The diagnose hook` pass in `tests/plugin-api.bats`
  and `tests/diagnose.bats`.
- [x] 3.6 `docs/src/writing-a-plugin.md` documents `clean`, `copy`, `after_push`, `check_image`, `instruct` and `diagnose`,
  with what a failure costs for each, and says that a hook doesn't upload or download by itself.
  Verify: `hk check --all` passes, and each documented line runs as written in a scratch plugin.

## 4. One archive flow

- [x] 4.1 Replace `persisted` in `lib/oshbx/sandbox.sh` with `probe DIR...`
  (one line per directory: `<kind> <entries> <sockets> <hash>`;
  the listing is every file as `cksum` prints it and every link as `path -> target` from `readlink`,
  sorted with `LC_ALL=C sort` and hashed with `cksum`; no `stat` and no time is read,
  with a `shortcut:` comment that a change of mode alone isn't a change), `pack DIR`
  (`tar -C `${DIR%/*}` -cf - -- `${DIR##*/}` | gzip -1` on stdout, `set -o pipefail` when the shell has it),
  `unpack ARCHIVE DIR` (`mkdir -p` of the parent, `umask 0`, `tar -C `${DIR%/*}` -xzf ARCHIVE -p`) and `platform`
  (`<arch>-<libc>`, with `ld-linux-*` looked for under `/lib` and under `/lib/<triplet>/`).
  Verify: each command run as text with `sh -c` on a scratch tree with a link, a FIFO, a socket,
  a `0755` file and a `0755` directory prints what design.md says on this Linux host, and a round trip passes: `pack`,
  then `unpack` into an empty tree under a umask of `077`, gives the same probe hash, with the modes and the link.
- [x] 4.2 Add `sx_to FILE CMD...` next to `rsh` in `oshbx`
  (the stdout of the sandbox command into FILE as it is, nothing through `clean`,
  the limit of 2 MiB on the capture of stderr alone), and rewrite `state_save`: one `probe` call;
  a directory that is gone, empty or a link keeps its entry and, when oshbx holds an archive of it,
  warns naming `oshbx rebuild <dir>` (with none it says nothing, persist and cache alike);
  a hash equal to the one in `<entry>.hash` leads to no save and no line; otherwise `sx_to <entry>.new pack DIR`,
  then `gzip -t` and `tar -tzf` on the host and a listing of `entries - sockets` lines,
  then the rename into `<entry>` and the new `<entry>.hash`, with the archive `0600`;
  a failed save of a persisted directory warns and returns 1, of a cache warns and goes on.
  The warning of a failed save names `oshbx pull <dir>` (try again), `oshbx discard <dir>`
  (give up what changed since the last copy)
  and `oshbx discard --state <dir>` (drop every saved directory of that sandbox too),
  with the directory of the repository.
  An entry is `STATE_DIR/SANDBOX.state<DIR>.tgz` for `persist` and `STATE_DIR/SANDBOX.state<DIR>.<platform>.tgz`
  for `cache`. oshbx names the directory and the size of the archive when it saves one.
  Verify: the scenarios of `A save only when something changed`
  (`Nothing changed`, `A link recreated`, `A file rewritten with the same size`),
  `Saved state is data`, `A pull never replaces a copy with nothing`, `The directory a message names`
  (The directory in a warning)
  and `A failed save keeps the last copy`
  (`The end of a session`, `Before a replacement`)
  pass in `tests/sandbox-volumes.bats`,
  and `A stream to a file` passes in `tests/sandbox-calls.bats` with an archive over 2 MiB.
- [x] 4.3 Rewrite `state_restore`: for each entry that exists, `rsh mkdir -p /sandbox/.oshbx-sync`
  (a fresh sandbox has no such directory and the upload of a file doesn't make it),
  `up` it to `/sandbox/.oshbx-sync`, `rsh unpack` into the parent of the directory, then `probe DIR`,
  and the sandbox must list at least as many entries as the archive.
  A damaged archive, a failed upload or unpack,
  or a sandbox with fewer entries removes the sandbox and stops for `persist`,
  with what OpenShell said when it said something,
  the path of the archive and that removing that file alone starts without it,
  and with `oshbx discard --state <dir>` as the way to start without every saved directory of that sandbox;
  for `cache` it deletes the entry, warns, and goes on.
  The entry stays in both cases for `persist`.
  Verify: the scenarios of `A persisted directory is saved on the machine` and `A failed restore removes the sandbox`
  (A copy that doesn't arrive whole among them)
  pass, and the tests of `tests/pull.bats`, `tests/pull-recovery.bats`,
  `tests/pull-conflicts.bats` and `tests/sandbox-lifecycle.bats` that touch the saved state pass with an archive.
- [x] 4.4 The `cache` lines go through `state_save` and `state_restore` with the platform the sandbox reports,
  read once per command that needs it.
  An entry of another platform isn't restored and oshbx says nothing.
  A failure of a cache is a warning, before a replacement too.
  `tests/bin/uname` passes through unless `MOCK_PLATFORM` is set,
  so that the tests give an entry the same way on every host.
  Verify: the scenarios of `A cache` (The tools of a repository, Another platform, Both),
  `A pull saves the state` and `A cache before a replacement` pass in `tests/sandbox-volumes.bats`.
- [x] 4.5 `unpack` extracts under `umask 0`, with `-p` where tar takes it,
  so that a `0755` file and directory come back with their modes under GNU tar, bsdtar and busybox tar,
  which all apply the umask of the user otherwise.
  Verify: the `Modes` scenario passes with a umask of `077` in the sandbox,
  and the same tree unpacked in the sandbox of this session with its tar keeps the modes.
- [x] 4.6 `pack` and `unpack` in the sandbox check for `tar` and `gzip` and fail naming the one that's missing,
  and the message on the host gives the two ways out: add it to the image of the sandbox,
  or end what the plugin persists with a drop-in holding `persist` alone.
  Verify: `A sandbox without tar` passes in `tests/sandbox-volumes.bats`
  and `A sandbox without tar` passes in `tests/portability.bats`
  (a `tar` that fails, first on PATH for the command that ends the session).
- [x] 4.7 Mocks and assertions on calls: `tests/bin/openshell` and the tests that assert the sandbox calls
  (`tests/sandbox-calls.bats`, `tests/push.bats`)
  follow `probe`, `pack`, `unpack` and `platform`; a failing `pack` is `MOCK_EXEC_FAIL=pack`;
  the tests of the download mock move to the upload mock.
  Verify: `bats tests/sandbox-calls.bats tests/push.bats tests/sandbox-volumes.bats tests/sessions.bats` passes.
- [x] 4.8 Docs: `docs/src/configuration.md`
  (`Saved state`: one archive per directory and a save when its hash changes, where it is, `oshbx rebuild <dir>`,
  `oshbx pull <dir>`, `oshbx discard <dir>`, `oshbx discard --state <dir>`, `oshbx prune --state`, and what a cache is;
  `Volumes`: the `mount` line), the README
  (that a sandbox needs `tar` and `gzip` to save what the plugins persist or cache, and where to add them),
  and `docs/src/security.md` say that an archive holds links and modes and is as untrusted as what the agent prints.
  Verify: `hk check --all` passes, and the commands the pages name run as written.

## 5. `oshbx plugins` and the fixes in the same code

- [x] 5.1 `config_set` replaces a line of `config` where it is, keeps a comment above the line and one at its end,
  and leaves out a word that is no name, saying so.
  Verify: the scenarios of `oshbx never writes there` pass in `tests/configuration.bats`
  (`A comment kept`, `A trailing comment kept`, `A word that is no name`).
- [x] 5.2 The overview of `oshbx plugins` puts the plugins that are on first, then those that are off,
  and in each the harnesses, the credential plugins, then the plugins of no group,
  in name order with the default first in its group; the widths of the columns come from the longest value;
  a line ends with the tier (`code` with a `plugin.sh`, `data` otherwise), the trust
  (`trusted` for a bundled plugin or one with a record, `changed`, `untrusted` for one that is on without a record,
  `-` for one that is off) and `+ N drop-ins`; a drop-in directory,
  a directory that is no plugin and a word that is no name don't get a line.
  The header gives the two last columns,
  and the overview says when it left a word out and when a `.d` isn't the directory of a plugin.
  Verify: `The order of the lines of the overview`, `The tier and the trust of a line`,
  `A drop-in directory in the overview`
  (`With drop-ins`, `A directory that names no plugin`, `A word that is no name`) and `The overview` (The order) pass.
- [x] 5.3 `oshbx plugins GROUP default NAME` tells whether NAME is of the group before whether it is on;
  `oshbx plugins disable NAME` drops NAME from the `GROUP=` lines, `default` included, and says so;
  `oshbx plugins enable` refuses, before it asks,
  a second plugin with a `driver` line and a directory with none of the six files;
  the stop of a command on a directory with none of the six files says `oshbx plugins disable NAME`,
  and the stop on a name that is not allowed says to edit the `plugins=` line of `config` and gives its path;
  `oshbx plugins` reads the groups without loading a plugin.
  Verify: `The group before the state in default`, `What disable removes`
  (The default turned off),
  `The names enable refuses` (A second driver, A directory that is no plugin), `Checks on names and files`
  (`No plugin file`, `A name that is not allowed`)
  and `plugins runs before the plugins load` pass in `tests/configuration.bats`.
- [x] 5.4 `forget_state` in `lib/oshbx/sync.sh` skips `<sandbox>.sync.lock` alone:
  it runs under the sync lock on descriptor 7.
  Verify: `The state forgotten` passes in `tests/sessions.bats`, the mock log of that test has no leak line,
  and a stale session lock of the same sandbox is still removed.
- [x] 5.5 The profile gate of `lib/oshbx/setup.sh` and the profile check of `lib/oshbx/diagnose.sh` name each profile
  that changed or is new.
  Verify: the scenarios of `The stamp of the last setup` and `The profiles` pass in `tests/setup.bats`
  and `tests/diagnose.bats`.
- [x] 5.6 `docs/src/writing-a-plugin.md` says that the hooks of a plugin run in the shell of oshbx,
  which holds the sync lock on descriptor 7 and a session its lock on descriptor 9,
  that a process a hook starts inherits both,
  and that a hook closes them for a process that keeps running after the command.
  Verify: `The documentation says so` holds for the page, and `hk check --all` passes.
- [x] 5.7 `oshbx plugins disable NAME` deletes from OpenShell, for a plugin that brings a profile,
  the provider of that profile and then the profile
  (`openshell provider delete ID`, `openshell profile delete ID`),
  says what it removed (`removed the provider `anthropic` and the credential it held, which isn't printed`) and
  that the saved state of the plugin stays and comes back when it is turned on again;
  when OpenShell doesn't contain a provider there is nothing to remove and oshbx says nothing.
  When it fails at either, it warns with both commands and goes on.
  It removes the lines of the profiles of that plugin from `profiles.sha256` and writes nothing when it holds none.
  Verify: `The provider goes`, `No provider to remove`,
  `The gateway refuses` and `The saved state of a plugin turned off`
  (The saved state stays)
  pass in `tests/configuration.bats`, with the two calls in that order in the mock log,
  and `A plugin turned off` and `A plugin without a profile turned off` pass in `tests/setup.bats`.
- [x] 5.8 `run_hook` runs ``$fn` || die `the ${hook} hook of ${OSHBX_PLUGIN} failed`` for every hook it runs itself;
  `credential` is read by its status (5.9) and `capture_hook` warns as it does.
  Verify: `A hook that fails names its plugin` passes in `tests/plugin-api.bats`, with one test per hook kind
  (`session_pre`, `push_clean`, `push_post`, `push_all_post`, `setup_pre`, `setup_post`, `image_built`, `diagnose`).
- [x] 5.9 `credential VAR` returns the status of the hook, which `lib/oshbx/setup.sh` reads.
  Status 1 means the plugin has no value (the placeholder when the credential is optional, a stop otherwise).
  Status 2 means it couldn't read the value and said why in what it printed.
  Any other status stops the setup with the plugin, the credential and the profile.
  A stop leaves the provider's value as it was.
  When no plugin gives the value, oshbx says to store it,
  and to turn on another credential plugin and make it the default only when one is off.
  `pass_credential` returns 1 for a missing entry and 2 for a `pass show` that fails;
  `keychain-macos` and `secret-service-linux` make the same distinction.
  Verify: the scenarios of `The credential hook`
  (`No plugin gives it`, `A hook stops on it`, `An entry it can't read`)
  and `An optional credential` pass in `tests/setup.bats`, and the `pass` plugin's tests cover both statuses.
- [x] 5.10 `plugin_group` counts a line `function name_credential()` as a definition.
  Verify: `Defined with the word function` passes in `tests/plugin-api.bats`.
- [x] 5.11 `compute_driver_mounts_json` builds its JSON with `jq`, so a target with a backslash or a quote is sent as it is.
  Verify: `A target with a backslash` passes in `tests/sandbox-volumes.bats`
  (a document that `jq` parses and whose target equals the directory).
- [x] 5.12 `lib/oshbx/diagnose.sh`: the last line says `a check failed: fix it, then run oshbx diagnose again`;
  it runs `pick harness` and `pick credential` as a session does and reports what each stops on,
  with a failure when a profile that is on gives a credential it needs and no credential plugin is on;
  for each `copy` line of a plugin that is on whose source is missing,
  a note `NAME: no <path> on this machine, the agent runs without it`, which never makes `diagnose` fail;
  the messages print plugin names, as `oshbx plugins enable claude`, never a `<placeholder>`.
  Update the tests that assert the old closing line.
  Verify: the scenarios of `It goes on after a failure` (The closing line), `The picks of a session`
  (`No credential plugin on`, `A credential that isn't needed`),
  `A copy source that is missing`, `The profiles` (No profile) and `No harness on` pass in `tests/diagnose.bats`.
- [x] 5.13 `read_config` stops on a key that is there twice, naming the key and the file; `oshbx plugins enable`,
  `disable` and `default` stop the same way and leave the files as they are,
  while `oshbx plugins` still prints the overview.
  Verify: `A setting twice` and `The plugins words on a broken config` pass in `tests/configuration.bats`.
- [x] 5.14 In the entry point, a first word that is no command, no harness and no directory says that it's no command,
  prints the usage to stderr and exits with status 1; when no directory of that name is there,
  a harness that is off says so and names `oshbx plugins enable NAME`,
  and a plugin that is on and no harness says that it doesn't start a session;
  `help` is a command before the dispatch that treats a word as a directory,
  and `oshbx help` prints the usage to stdout and exits with status 0;
  `discard` takes `--state` after it and before its directory, saves first as it does today
  (a failed save there prints one line, that the last copy stays, without any command),
  and with `--state` doesn't save and removes `<sandbox>.state` whole, and says so;
  the usage has a line per command with `discard --state`, `-v` and `--version` in its first line,
  and prints the line of the command first when its words are wrong.
  Verify: `help`, `help beside a directory of that name`, `The option of discard`, `The option somewhere else`,
  `The line of a command`, `Usage`, `A word that is no command` and `A harness that is off`
  (`A harness that is off`, `A plugin that is no harness`)
  pass in `tests/command-interface.bats`, and `Discard with the state flag`, `A save that fails` and "Gone,
  with the state flag" pass in `tests/sandbox-lifecycle.bats`.
- [x] 5.15 `oshbx halt` opens the lock of a sandbox in the braced form, as `sync_lock` does; when it can't,
  it warns with the remedy and goes on to the next sandbox.
  The exit status is 1.
  Verify: `halt goes on` passes in `tests/sessions.bats`.
- [x] 5.16 Docs: the example `config` of `docs/src/configuration.md` names a harness that is on;
  `docs/src/commands.md` describes `discard` as it behaves
  (it forgets the sandbox and keeps its tree under a git ref, and `discard --state` forgets every saved directory too).
  Verify: a test in `tests/configuration.bats` writes the example block of the page as `config`,
  and `oshbx plugins` and the picks accept it; `hk check --all` passes.
- [x] 5.17 Network drop-ins in `lib/oshbx/lifecycle.sh`: `network_fragments` prints,
  for each plugin that is on and isn't reset,
  its `network.yaml` and then the `*.yaml` drop-ins of its drop-in directory in name order,
  and nothing of its own when a `*.conf` drop-in holds `network` alone;
  the duplicate-key check and the refusals of `network_policies` and `network_middlewares` run over that list,
  so a key of a drop-in that is already in the plugin's own file stops oshbx naming both files;
  no YAML is cut or parsed.
  Verify: the scenarios of `Network rules of a drop-in`
  (`An entry added`, `The rules reset`)
  and `A drop-in adds and never replaces`
  (`An entry declared again`, `A key of another plugin`)
  pass in `tests/sandbox-policy.bats`, and `The policy is assembled at each start` passes there too.

## 6. The bundled plugins

- [x] 6.1 `claude`, `codex` and `opencode`: write `plugin.conf` as design.md lists
  (`check_image claude`, `check_image codex`, `check_image opencode`),
  write the `sandbox.sh` of each (`oshbx_claude_clean`, `oshbx_codex_clean`, `oshbx_codex_trust`,
  `oshbx_opencode_clean`, with plain words where the hooks had brace lists), and remove `plugin.sh`;
  `oshbx_codex_trust` says, when it can't trust a checkout,
  that Codex will ask at each session whether to trust the directory and how to trust it by hand.
  Verify: the tests of the three harnesses in `tests/bundled-harnesses.bats` and `tests/bundled-plugins.bats` pass,
  with the scenarios of `What a bundled harness declares` and `A checkout it can't trust`,
  and the mock log shows the clean-up commands before the copies.
- [x] 6.2 The instructions file in the layers of the three harnesses:
  `plugins/opencode/image/Dockerfile` copies `oshbx-instructions.md` to `/etc/opencode/`
  and `opencode.jsonc` lists `/etc/opencode/oshbx-instructions.md` in `instructions` after `sandbox.AGENTS.md`;
  `/etc/claude-code/CLAUDE.md` becomes the text of oshbx followed by the file
  (the `COPY` of the link replaced by a concatenation of the two staged files);
  the step of the Codex layer that embeds `sandbox.AGENTS.md` in `/etc/codex/requirements.toml` embeds the
  concatenation.
  Verify: the scenarios of `The instructions reach the agent` pass as text checks in `tests/bundled-harnesses.bats`,
  and as files in the built images in `integration/image/sandbox-image.bats`.
- [x] 6.3 `github` and `skills`: write `plugin.conf` and `sandbox.sh`
  (`oshbx_github_git`, `oshbx_skills_clean`, and `copy ~/.agents/skills /sandbox/.agents/skills` for skills),
  remove `plugin.sh`.
  Verify: their tests in `tests/bundled-plugins.bats` pass, the listing of the files of `github`
  (`Nothing else`)
  holds `sandbox.sh`, and a failing `oshbx_github_git` prints what the sandbox said and lets the push go on.
- [x] 6.4 `docker-mcp`: `plugin.conf` with the `mount` line, the two `instruct` lines of `The instruction of docker-mcp`,
  and `diagnose http://127.0.0.1:8811/health` with a text that gives a gateway bound to another address;
  remove `plugin.sh`; `profile.yaml` without `allowed_ips`, naming `host.openshell.internal`, port 8811,
  `/mcp` and protocol `mcp`.
  `docker` and `podman`: a `plugin.conf` with `driver docker` and `driver podman`, `plugin.sh` kept.
  `pass`, `keychain-macos`, `secret-service-linux` and `openspec`: a `plugin.conf` with a one-line `description`.
  Each conf has a one-line `description`, and no conf has a format or a version line.
  Verify: the scenarios of `The Docker driver plugin`, `The Podman driver plugin`, `The gateway check of docker-mcp`,
  `The instruction of docker-mcp`, `The mount of docker-mcp`, `The endpoint of the gateway`,
  `The profile of GitHub comes with the plugin` and `The profile of the Docker MCP Gateway comes with the plugin` pass,
  with `ok    docker-mcp` and `FAIL  docker-mcp:` in the output.
- [x] 6.5 `mise`: `plugin.conf` with `cache /sandbox/.local/share/mise/installs`,
  `after_push mise $TARGET` and `check_image mise`;
  `oshbx_mise` in `sandbox.sh` returns when the directory holds none of the four mise config files
  and says to run `mise install` inside the sandbox when the install fails; remove `plugin.sh`.
  Verify: the scenarios of `The mise layer`, `The tools of a repository`
  (with `It fails`) and `The tools of a repository are a cache` pass in `tests/bundled-plugins.bats`.
- [x] 6.6 The README of `docker-mcp` and `docs/src/plugins/docker-mcp.md`:
  a section `The tools of the gateway itself` gives the nine tools, says that the profile has no rule against them,
  names the switch of the gateway (`docker mcp feature disable dynamic-tools`)
  and shows the drop-in `docker-mcp.d/gateway-tools.yaml`, a drop-in of the user's: an entry with the host, port, path,
  protocol, enforcement and the three binaries of the profile and no `allowed_ips`,
  and a `deny_rules` list of `tools/call` for the nine tools, placed as `openshell policy lint` accepts;
  it says that the entry gives the endpoint as the profile does,
  so that a change of the profile needs a change of the entry.
  A section with two gateway facts.
  The gateway listens on every interface of the host unless told otherwise, and the token guards the port.
  It makes a token and logs it when `MCP_GATEWAY_AUTH_TOKEN` isn't set, and the page says to run it with a token,
  with `--transport streaming --port 8811`.
  `The instruction line` says that the plugin brings both lines, and hands none over.
  `An allowlist of your own` keeps the copy, since a profile is one file,
  and says that the copy stops following upstream.
  Verify: a test in `tests/bundled-plugins.bats` extracts the entry from the page and asserts the nine names
  and the same host, port and binaries as `plugins/docker-mcp/profile.yaml`, without `allowed_ips`
  (`The entry of the README`, `A profile that changes`); `The two facts` is a grep of the page.
  `hk check --all` passes.
- [x] 6.7 The README of each plugin that converts lists `plugin.conf` under what it holds,
  and `docs/src/plugins/*.md` follow: mise's page says the tools are a cache that comes back on the same platform,
  where the archive is, how big it gets, which file to remove to drop it,
  and how to add a network rule or drop the ones the plugin brings with a drop-in
  (`mise.d/10-reset.conf` with `network`, then `mise.d/20-mine.yaml`,
  a copy of the wanted entries of the plugin's own file, whose keys start with `mise_`);
  `opencode.md` no longer tells of a plugin named to sort after `opencode`;
  the README of oshbx names the bundled plugins that have a `plugin.sh`.
  Verify: `The page says so` (of `The network rules of mise`)
  and the scenarios of `The tools of a repository are a cache` pass
  as greps of the page in `tests/bundled-plugins.bats`; `hk check --all` passes,
  and each page's commands run as written.
- [x] 6.8 `integration/gateway/state.bats` checks an archive round trip against the real gateway:
  a persisted directory with a link and a `0755` file comes back whole after `rebuild`,
  a second session that doesn't change a file doesn't save,
  the hash of the mise cache is the same after a `mise install` that had nothing to install,
  the time of the stream through the gateway is written next to the size of the archive,
  and the mise cache makes `mise install` say the tools are installed already after a replacement sandbox.
  Verify: the file passes where a gateway is registered and the driver runs,
  and fails before its first test where neither does.
- [x] 6.9 `lib/oshbx/sandbox.AGENTS.md`: two bullets under `The checkout`, as `Instructions on what the user sees` says.
  The user is on the host and the checkout is all they read, and a file to show goes into the checkout,
  at a path git doesn't ignore.
  The directory of a plugin is left to its `instruct` lines: `docker-mcp` has a second one.
  Verify: the tests of `tests/plugin-api.bats`
  that compare the whole instructions file pass with the second line of `docker-mcp`;
  `vale lib/oshbx/sandbox.AGENTS.md` passes.

## 7. Integration checks

- [x] 7.1 The whole suite passes: `bats --recursive --print-output-on-failure tests`.
- [x] 7.2 The lint passes: `hk check --all`, with shellcheck on the host side and on the sandbox side as busybox ash,
  `sh -n` on the POSIX side, and `macos-gnu-flags` reporting nothing new.
- [x] 7.3 The change validates: `openspec validate oshbx-plugin-model --strict`.
- [x] 7.4 `integration/gateway/docker-mcp.bats`: it starts the gateway from its image with a token,
  one server without a key (`duckduckgo`) and streaming on port 8811,
  and checks from a sandbox of oshbx with the driver of the CI runner
  (the profile pins no address):
  without the drop-in of the user's, `tools/list` shows `mcp-add`; with it, none of the nine tools is listed,
  `tools/call` of `mcp-add` is refused and `search` of `duckduckgo` passes;
  `openshell policy lint` passes on the assembled policy.
  It runs the same entry without `binaries` too and records whether the gateway still denies with it;
  the spec and the page keep the three binaries either way (a later change edits them if the entry works without).
  It also checks that a call from the harness of a sandbox passes the Origin rule of the gateway.
  Verify: the file passes where the gateway image runs, and fails before its first test where it can't.
- [x] 7.5 `integration/gateway/setup.bats`: a credential hook that exits with 2 leaves the token the gateway's provider had,
  and `openshell provider get mcp-gateway` fails after `oshbx plugins disable docker-mcp`.
  Verify: the file passes where a gateway is registered, and fails before its first test where none is.
- [x] 7.6 `integration/image/sandbox-image.bats`: in the image of each harness, with `docker-mcp` on,
  the instructions contain its lines under its heading.
  With `docker-mcp` off, they contain no line of a plugin.
  Verify: the file passes where the driver builds, and fails before its first test where it can't.
- [x] 7.7 CI: the workflow installs `zsh` and `fish` so the completion tests of 1.9 run under the three shells,
  and the gateway job can pull the gateway's image.
  Verify: a run of the workflow is green with the three parts exercised.

## Workflow follow-up

- Archive the change after the project's review requirements are satisfied.
- Verify the archived result: the deltas are merged into `openspec/specs/`,
  and `openspec validate --all --strict` passes.
- Raise a change of its own for what this one leaves:
  a pull that says when the sandbox contains a stash or a commit past the pushed one,
  and `oshbx discard` that keeps the agent's commits.
- Consider a YAML reader of its own (a private copy of `yq` 4 fetched by oshbx,
  or reading what OpenShell exports as JSON), if a plugin ever needs an edit of one network entry or a profile:
  the `yq` of Debian and Ubuntu is another program, so it can't come from the package manager under that name.
