# Design

## Context

See proposal.md - Why.
Facts behind the approach:

- oshbx is one bash process.
  It sources `lib/oshbx/*.sh`, then the `plugin.sh` of every plugin that is on
  (`load_plugins`, before anything else), for every command but `ls`, `halt`, `plugins`, `help`, `-v` and `completion`.
  Today a plugin declares by calling `oshbx_harness`, `oshbx_persist`, `oshbx_mount` or `oshbx_driver` while it loads,
  and its hooks (`<plugin>_<hook>`) run from `run_hook`.
  Whatever a plugin gets is known only to someone who reads its code.
- The host is macOS or Linux with the tools that come with it.
  It lacks a YAML parser: `sha256sum` is a function over `shasum` on macOS, and `jq` is the one dependency.
  That stays so: `yq`, the YAML tool, is another program with the same name on Debian and Ubuntu (decision 11).
  A plugin file has to be something oshbx can read with bash.
- The only transport that works on every driver is `openshell sandbox exec`, `upload` and `download`
  (`sx`, `up`, `down`).
  `rsh` sends the sandbox library as text on every call and passes stdout through `clean`, which rewrites bytes:
  an archive can't travel through it.
  `sandbox exec` streams a command's stdout as it is and returns the remote exit status.
  That makes a stream through `sx` the one way out that doesn't need space in the sandbox.
- `state.sh` saves each persisted directory as a plain copy with `down`,
  and copies it at every pull whether or not it changed.
  Links are lost and modes become `0600`/`0700`.
  Measured on the mise directory of this repository's sandbox (1.1 GB, 20,692 files, 90 links).
  `tar | gzip -1` gives 349 MB in 16 s and unpacks in 9 s.
  The raw tar takes 1 s, and `mise install` with nothing to do takes 2.2 s.
  One `mise install` that adds one tool makes every alias link under `installs/` and every shim again.
  A fresh sandbox currently downloads all of it again.
- The tests run the sandbox library on the host: `tests/bin/openshell` runs what it is told to exec,
  with `/sandbox` mapped to a test directory.
  That library is POSIX and macOS-compatible,
  and the lint rule `macos-gnu-flags` reports a GNU option unless the macOS form is next to it.
- The fixtures turn plugins on through one helper, `config_plugins`
  (`plugins_on`, `stub_harness`, `write_plugin`, `use_bundled`: about 310 call sites),
  and `write_plugin` fixtures hold `oshbx_harness` lines in 139 places.
- The repository already assembles text from parts in the sandbox:
  `/etc/profile.d/<plugin>.sh` and `/etc/claude-code/managed-settings.d/<plugin>.json`.
  The drop-in directory is that idiom on the host.

## Goals / Non-Goals

**Goals:**

- One reader for the declarations, which feeds the same lines to what oshbx does and to what the user is shown.
  The same reader gives what is hashed.
- One save and restore path for `persist` and `cache`, which differ only in what a failure costs.
- A plugin that doesn't need host code has none,
  and nothing of a plugin of the configuration folder runs before its trust is checked.
- A user's change to a released plugin is a drop-in of their own, never a copy of the plugin.
- The tests record trust through the production function, not through a switch in the code.

**Non-Goals:**

- Enforcing in the shell that a hook doesn't call `up` or `down` (a plugin with `plugin.sh` shares the shell).
- A store shared by sandboxes, deduplication, compaction, or a size cap.
- Reading the conf of a plugin for `ls`, `halt`, `plugins`, `help`, `-v` and `completion`,
  beyond what the overview prints.
- A place for imported plugins and a lock file: where they go is decided
  (decision 14); both are built with the registry, not before.
- A merge of a profile or of an image layer, and an edit of one network entry: those are a plugin's own files.
  A drop-in holds conf lines and sandbox code, and network rules that are added whole.
- A YAML parser on the host, `yq` or any other (decision 11).
- A trust question for a bundled plugin: it comes inside oshbx, whose own code nobody is asked about either.

## Decisions

### 1. One reader: `conf_load`, and `conf_expand` without eval

`lib/oshbx/plugin.sh` gets `conf_load FILE`,
called by `load_plugin` and by `plugins enable` for the `plugin.conf` of a plugin and then
for each `*.conf` drop-in of its drop-in directory.
It reads line by line.
A line whose first non-blank character is `#` is a comment, and a `#` elsewhere is a character,
so a sentence may contain a channel.
Blank lines are nothing.
A `plugin.conf` doesn't give a format or a version: nothing read them.
A key oshbx doesn't know stops it, which is the check a format number gave.
A registry brings a `needs` line for what a version line would say.
Each line is split into a key and words, and every value goes through `conf_expand`.
That walks the string with parameter expansion and replaces, and never with `eval`: `$NAME`,
`${NAME}` and `${NAME:-default}`.
A `~` is expanded at the start of the value and at the start of the default.
A variable that isn't set gives an empty value.
`$$` is a literal `$`.
A `$` in another form stops oshbx with the value and the form.
A quote and a backtick are characters, because nothing is evaluated and a sentence has apostrophes.
A refusal that meets one says that a value isn't quoted.

The reader checks each key's arity (the table in the spec "The keys of the conf").
`driver` and `check_image` take their value like every key, so a key alone on a line means one thing.
It checks that `description`, `harness` and `driver` are there once at most in a `plugin.conf`,
and that `persist` and `cache` name a directory below `/sandbox`.
It also checks that the paths are canonical and that no persisted or cached directory contains
or sits in another persisted, cached or mounted one.
The check includes what `copy` and `diagnose` may reach (decision 9).
It refuses before anything runs, naming the plugin, the file and the line.
The `plugins` command greps a conf and parses nothing, so a conf that is refused can always be turned off.

The result is one array per key that repeats
(`OSHBX_CLEAN`, `OSHBX_AFTER_PUSH`, `OSHBX_CHECK_IMAGE`, `OSHBX_DIAGNOSE`, `OSHBX_INSTRUCT`, `OSHBX_NETWORK_RESET`,
plus `OSHBX_COPY`).
They are in load order: plugin by plugin in the order of decision 4, and in file order within a plugin.
`OSHBX_PERSIST`, `OSHBX_CACHE`, `OSHBX_MOUNTS` and `OSHBX_DRIVER` keep their names
and fill from the conf instead of from calls.
Every place that runs something of a plugin walks the array of its key.

The arguments of `after_push` are the exception: `$TARGET` isn't known when the plugins load.
Those words are expanded by the same `conf_expand` at the moment the command runs, in `sync.sh`,
where the variables of a hook are set.

*Why not:* sourcing the conf (what this change removes: the file would be code again).
YAML or TOML (no parser on a plain macOS host, and none is added).
JSON (`jq` is there, but nobody writes a JSON file by hand for five lines).
A quoted grammar (quoting is what makes a value able to mean two things, and the keys don't need it).
A `format 1` first line and a `version` key (nothing reads a format number but the reader that would stop on an unknown
key anyway.
A version oshbx compares nothing against).

### 2. Two tiers, and `plugin.sh` holds hooks alone

`plugin.sh` holds hooks alone: the four functions a plugin declared with
(`oshbx_harness`, `oshbx_persist`, `oshbx_mount`, `oshbx_driver`) are gone.
A `plugin.sh` that still calls one fails with bash's own `command not found`, which gives the file and the line.
What `oshbx_driver` did besides recording the name
(binding `<plugin>_driver_<hook>` to `compute_driver_<hook>` when the plugin doesn't define it)
moves into `load_plugin`, for the plugin whose conf holds the `driver` line.

A plugin without `plugin.sh` is loaded without sourcing anything.
The core runs what the conf declares in the phase of the hooks
(`sync.sh` around `run_hook push_clean` and `push_post`, `lifecycle.sh` at `run_hook image_built`,
and `diagnose.sh` at `run_hook diagnose`).
Within a phase the plugins go by one list, the order of decision 4.
Each plugin's hook runs with its own lines: its `push_post` hook, then its `copy` lines and its `after_push` lines.
A hook of a user's plugin still runs after what a bundled plugin copied, as name order lets it today.
Such a plugin doesn't run code of its own on the host.
Two of its lines make the host act.
`driver NAME` runs docker or podman there, and a layer's `RUN` runs on the host's daemon.
The wants say `host command docker` for the first, and the page on writing a plugin says the second.
`oshbx_runs` and `oshbx_copy_in` stay as they are for the plugins that keep hooks.
`oshbx_copy_in` serves the `copy` lines too, with one rule so that the destination is the one the spec names.
The entries are staged under a directory named after `SANDBOXDIR` and uploaded to the parent of `SANDBOXDIR`,
because OpenShell puts an uploaded directory at `DEST/<its name>`.
A line without an entry stages every entry of `HOSTDIR` the same way.

*Why not:* keeping declarations allowed in `plugin.sh` beside the conf
(two places to declare, and the wants would still need code reading).
A stub for each declaration function that stops with a tailored message
(compatibility with a version that is not released).
Isolating `plugin.sh` in a subshell (it defines hooks the core calls later).
All the hooks of a phase before all the lines (a hook of a user's plugin would run before what it used to follow).

### 3. Drop-ins: `plugins/<name>.d/`

The `plugins/` folder of the configuration may hold `<name>.d/` beside its plugins.
It is the drop-in directory of the plugin `<name>`, whoever provides it.
That is the bundled directory, or a directory of the configuration folder that replaces the bundled one
(that rule doesn't change).
Its drop-ins are regular files named `*.conf`, `*.sh` or `*.yaml`, applied in name order after the plugin's own file.
A name that starts with `.` or `#`, or ends with `~`, is ignored, and anything else stops oshbx naming the plugin,
the directory and the file.
A drop-in directory turns nothing on.
For a plugin that is off it is never read.
For a name that is no plugin oshbx warns once, naming the directory and the fix
(rename it to `<plugin>.d`, or remove it).
The overview says it too, or a misspelt name would be missed.
A drop-in never runs code on the host: a `plugin.sh` is "anything else."

- A `*.conf` drop-in goes through the same `conf_load`.
  Its lines add to the plugin's.
  A key that may repeat, alone on a line, resets it.
  The array of that key is emptied, as an empty assignment in a systemd drop-in resets the setting.
  In a `plugin.conf` a key alone stays the "missing value" error.
  `harness` and `driver` are refused in a drop-in: it adds and never changes what the plugin is.
  A group never depends on a drop-in, and a harness of one's own is a plugin of one's own.
  A `description` line in a drop-in replaces the one of the plugin.
  A bare `clean`, `after_push` or `check_image` stops oshbx.
  A drop-in can't take away what runs, since what a clean-up leaves behind is what a planted file needs.
  The error says to write the line to run instead.
  `persist`, `cache`, `mount`, `copy`, `instruct` and `diagnose` may be reset.
- A `*.sh` drop-in follows the rule of `sandbox.sh`
  (POSIX sh, functions `oshbx_<name>_*`, nothing that runs while it's read).
  `sandbox_text` sends it after the `sandbox.sh` of the plugin, so a function defined again replaces the one before.
  It goes through the same lint as `sandbox.sh`: shellcheck as busybox ash, `sh -n`.
  `load_plugin` runs `sh -n` on each drop-in too.
  One that doesn't parse stops oshbx, which gives the plugin, the drop-in and what `sh` said.
- A `*.yaml` drop-in holds network rules in the form of a `network.yaml`.
  It is one more network fragment of the plugin, assembled after the plugin's own file (decision 11).
  The line `network` alone in a `*.conf` drop-in resets the rules:
  the plugin's own `network.yaml` is left out and the `*.yaml` drop-ins stay.
- `plugin_files` names each drop-in too (`.d/<file>`), so the hash of the record and the wants cover it (decision 5).
  The overview ends the FROM of the plugin with `+ N drop-ins`.

A user's change is one small file.
It is a line for the agent.
It is also one more path removed, one more host for the sandbox, the end of the mount of docker-mcp.
Or a network rule of their own.
Nothing of the released plugin is copied, and an update of it arrives untouched.

*Why not:* a per-file overlay of the plugin's tree.
A profile, a policy and a layer are each one file.
None has a line to merge.
A directory that mixes a user's files with a released plugin's makes "which one is in effect" a question for every file.
A `KEY !` line (a bare key is the form readers of `systemd.unit(5)` know).
Conf drop-ins alone (sandbox code is where half of a plugin lives).
Users often ask for a clean-up that removes one more path, and network rules are what a user wants to add.
A drop-in that replaces `harness` (the group and the completions would depend on every drop-in).

### 4. Bundled first, then the configuration folder, name order within each

`plugins_enabled` sorts by two keys, then by the name.
The first is 0 for a name whose bundled directory loads and 1 for a name that loads from the configuration folder.
That includes a replacement of a bundled plugin.
`load_plugins` iterates that list, so hooks, lines, layers, `check_image` and `diagnose` all follow it.
The overview prints in another order (on first, by group), which is a display matter.

Name order settles one thing alone: which of two plugins of the same place writes a file both write.
That is a collision of theirs.
The rule in the docs is that a plugin adds and never edits a file another plugin owns.
A user's change is a drop-in of the plugin, or a plugin of their own that runs after it.
Nobody edits the directory of a released plugin.

*Why not:* an `after NAME` key (an order declared by hand breaks when a plugin is turned off,
and it is deferred with the registry).
The order of the `plugins=` line (a line oshbx rewrites sorted).

### 5. Trust: the record and its check at load

**The files that count** (`plugin_files DIR DROPIN`): one function prints the files of a plugin that oshbx reads,
relative to its directory.
It prints `plugin.conf`, `plugin.sh`, `sandbox.sh`, `profile.yaml` and `network.yaml` when they exist,
every file under `image/`, and every drop-in of its drop-in directory as `.d/<file>`, sorted.
The check of `load_plugin` that a directory contains something oshbx knows takes the list from it and from nowhere else.
The hash of the record and the wants use that list too.
A `README.md` or a `.git` isn't read, so it isn't hashed.
A new kind of file is added in that one function.

**Wants** (`plugin_wants DIR NAME`): one text a user reads.
It starts with the name and its description when the plugin has a conf.
Next come the lines of the conf and of the conf drop-ins as written, with what each expands to when that differs
(`copy ${CLAUDE_CONFIG_DIR:-$HOME/.claude} ... -> /home/me/.claude`).
`host command docker` follows a `driver` line.
Then comes one line per file of `plugin_files` that gives something: `profile <id>` for a `profile.yaml`,
followed by `mcp: every tool` when its endpoint allows every MCP method.
`network rules of <path>` is for a `network.yaml` and for each `*.yaml` drop-in, with the path of the file,
and `layer <file>` for each file under `image/`.
Each `oshbx_*` function of a `sandbox.sh` or of a `*.sh` drop-in gives `sandbox <function>`.
`host code` comes when there is a `plugin.sh`, and `file <name>` for a kind the function doesn't know.
That way nothing is left unlisted.
Read with `grep` over the conf and the names of the functions, never by sourcing,
and with no line per host. oshbx would have to read the hosts out of the YAML itself (decision 11).
The lines are compared as written, so a variable that changes value on the host is not a change of the plugin.
`oshbx plugins wants NAME...` prints them for any plugin, on or off, bundled or not, and asks nothing.
It exits with status 1 for a name that is no plugin or a plugin whose conf oshbx refuses.
For a directory of the configuration folder that replaces a bundled plugin,
it lists the files that differ from the bundled one.

**Who is asked**: a plugin of the configuration folder, and nobody else.
Its code and its lines are the user's own choice and may come from anyone.
A bundled plugin comes inside oshbx, and trusting oshbx is trusting it.
After an update of oshbx, a question for every plugin that is on would come again for files the update brought,
one plugin after another.
A drop-in never runs code on the host, so it is never asked about either.

**Record**: one file per plugin of the configuration folder, `STATE_DIR/trust/NAME`, holding the wants shown,
a separator, and one `sha256sum` line per file `plugin_files` names, for both tiers.
A profile, a network policy and a layer give as much as code.
`prune` and `forget_state` match `*.env`, `*.state` and sandbox names only.
The folder remains after them.
`plugins disable` removes the file.

**Check**: `load_plugins` makes two passes.
The first reads the conf and checks the trust of every plugin of the configuration folder that is on.
With no record, or with a hash that differs, the command stops.
The second sources the `plugin.sh` files.
The stop reports every plugin that fails in one message.
It has one line, `oshbx plugins enable` with every name, and `oshbx plugins disable NAME` to turn one off.
Then, per plugin, come the wants lines added (`+`) and removed (`-`) since the record, and the files that changed,
are missing or were added.
It never asks.

**Enable**: `oshbx plugins enable [--yes] NAME...` loads each conf (a refusal stops it there, before any question).
It turns a bundled plugin on without a question.
For a plugin of the configuration folder it prints the wants and `replaces the bundled NAME`,
with the lines of `diff -rq` when a bundled one has the name.
It asks `Turn NAME on? [y/N]` on stdin, records each plugin agreed on,
and then writes `config` once with the names agreed on.
A state folder that can't be written stops it before `config` changes, naming the cause.
`y` and `yes` answer yes and anything else no; where no one can answer
(stdin at its end), oshbx names `oshbx plugins enable --yes NAME`.
Several names are asked one by one, and a refusal stops nothing else.
A plugin the user refuses stays as it was, off or on.
One that stays on keeps its record, `enable` itself says `oshbx plugins disable NAME`,
and the next command stops with the same name.
When there is a refusal the command exits with status 1.
A plugin that is on and matches its record says `on already`.
One that is on and changed is asked again.
A `driver` line on a second plugin, or a directory with none of the six files, is refused before the prompt.
A name that is a word of the command is refused there too
(`enable`, `disable`, `wants`, `harness`, `credential`, `default`).
The usage names `plugins enable --yes`.
The option goes before the names and nowhere else.

**Tests**: `config_plugins` ends by calling a helper, `trust`,
for every name it leaves on that loads from the configuration folder.
It is a subshell with `OSHBX_ROOT`, `OSHBX_CFG` and `STATE_DIR` set that sources `lib/oshbx/plugin.sh`
and calls `trust_record NAME`.
For that to work, the trust functions of `plugin.sh` read those three globals and `sha256sum` alone.
A fixture that changes such a plugin after turning it on calls `trust NAME` again, which is what a user does.
`integration/gateway/test_helper.bash` writes `plugins=` by hand in `world()`, so `world()` ends with `trust` too.
Fixtures that use bundled plugins alone don't need a record.

*Why not:* a question for every plugin.
After each update of oshbx every plugin that is on would ask again, one prompt per plugin.
A copy of the configuration folder on another machine would stop on every command.
A bundled plugin can do nothing oshbx itself doesn't.
The record in the configuration folder
(trust would be copied with a dotfiles repository, and the user would be asked about nothing).
An environment variable that skips the check
(a way around a trust in the code that enforces it. The other tests would then never run with a trusted plugin).
`--yes` alone (it refuses the broken fixtures the tests of refusals need).
Hashing the wants only for a data plugin (a profile or a policy is a want that changes when its file changes).
Hashing every file of the directory (a `README.md` would ask again for nothing,
and "what counts" would then be in three places instead of one).

### 6. One archive flow: probe, gate, stream, verify

The sandbox library (`lib/oshbx/sandbox.sh`) gets four commands in place of `persisted`:

- `probe DIR...`: one line per directory, in order: `<kind> <entries> <sockets> <hash>`.
  `kind` is `dir`, `empty`, `link` or `gone`.
  `entries` counts everything under the directory with `find`, itself included.
  `sockets` counts what tar leaves out.
  `hash` is the `cksum` of the sorted listing (`LC_ALL=C sort`) of every file as `cksum` prints it
  (`crc size path`, which gives the size too) and of every link as `path -> target`, from `readlink`.
  The hash doesn't depend on time: one `mise install` makes every alias link again.
  A hash over mtimes would save 349 MB at the end of a session that didn't change anything.
  No `stat` either, which keeps the probe the same on macOS, where the tests run it.
  `shortcut:` a change of mode alone is not a change, add the mode to the listing when a plugin needs it.
- `pack DIR`: `tar -C "${DIR%/*}" -cf - -- "${DIR##*/}" | gzip -1` on stdout, with no other output.
  The members are relative to the directory's parent.
  An archive unpacks into an empty tree exactly as it was packed.
  `set -o pipefail` when the shell has it.
  The host checks the result either way.
- `unpack ARCHIVE DIR`: `mkdir -p` of the parent, `umask 0`, `tar -C "${DIR%/*}" -xzf ARCHIVE -p`,
  then the archive is removed.
  GNU tar, bsdtar and busybox tar all apply the umask of the extracting user (busybox even with `-p`).
  That would turn a `0755` tool into `0700` under the `077` of a sandbox.
- `platform`: `<arch>-<libc>`, with `x86_64` or `aarch64` from `uname -m`, `musl` when `/lib/ld-musl-*.so.1` exists,
  `glibc` when `ld-linux-*` does under `/lib` or under `/lib/<triplet>/`
  (where Debian and Ubuntu keep it), else `other`.

The host side (`lib/oshbx/state.sh`) keeps its entry points `state_save`, `state_restore`,
`state_forget` and `state_kept`, and its callers (`pull.sh`, `sync.sh`, `lifecycle.sh`) don't change.
An entry is `$STATE_DIR/$SANDBOX_NAME.state<DIR>.tgz` for `persist`, `...<DIR>.<platform>.tgz` for `cache`,
and the hash of the last save is kept beside it in `<entry>.hash`.
Everything is under `<sandbox>.state/`, which `prune --state` and `discard --state` remove whole.

```text
  save (at a pull)                                   restore (at create)
  ----------------                                   ------------------
  rsh probe DIR...            one call               entry = <dir>.tgz | <dir>.<platform>.tgz
    |                                                  |  (platform: rsh platform, only for a cache)
    | kind gone, empty, link                           | no entry .............. nothing
    |   an entry held: keep it, name `oshbx rebuild`   | gzip -t or tar -tzf fails
    | hash == <entry>.hash                             |   persist: remove sandbox, stop,
    |   nothing, silent                                |           name `oshbx discard --state`
    | else                                             |   cache:   delete entry, warn, go on
    | sx_to <entry>.new pack DIR     raw stream        | rsh mkdir -p /sandbox/.oshbx-sync
    |   | tar -tzf fails, or the listing               | up entry /sandbox/.oshbx-sync --no-git-ignore
    |   | has not <entries> - <sockets> lines          | rsh unpack ... DIR
    |   v                                              | rsh probe DIR: fewer entries than the archive
    |   persist: warn, return 1  (last copy stays,     |   lists
    |   |        names pull, discard, discard --state) |   persist: remove sandbox, stop, entry stays,
    |   cache:   warn, go on                           |           name `oshbx discard --state`
    | mv <entry>.new <entry>; write <entry>.hash       |   cache:   delete entry, warn, go on
```

`oshbx discard --state [dir]` is the way out of a copy that can't be restored.
`discard` forgets the sandbox and keeps its tree under a git ref.
It saves what the sandbox contains first; when a save fails there it prints one line, `the last copy stays`,
and goes on.
With `--state` it skips that save and removes `<sandbox>.state` whole, every saved directory of that sandbox.
It says so, as `prune --state` does for a sandbox whose repository is gone.
A warning that names it lets the user choose between the two copies.
The `<dir>` of every such message is the directory of the repository.
That is the one that has the session or the one given on the command line.
The command can then be run as it is printed.
The error of a restore that fails also prints the path of the archive:
removing that file alone starts without that directory.

`sx_to FILE CMD...` is a sibling of `rsh` in the entry point: the same call with the stderr capped as `rsh` caps it.
The stdout of the sandbox goes into FILE untouched by `clean`.
The limit of `rsh` (`ulimit -f 2048` in the subshell) stays on the capture of stderr alone: on the file too,
it would end a save at 2 MiB.
A fresh sandbox has no `/sandbox/.oshbx-sync`, and the upload of a file doesn't make it,
so the restore does before the upload.
The host never unpacks an archive: it lists it (`tar -tzf`), which is safe on data the sandbox produced.
An archive is written beside the last one and renamed, so it is whole or absent, and it is `0600`
(`umask 077`, as today).
The host gives the directory and the size of the archive when it saves one.

A restore puts the archive back with the modes, links and FIFOs it holds.
The probe of the restored tree then gives the hash in `<entry>.hash`.
A session that doesn't change anything leads to no save and no stream.

*Why not:* `down` of the directory (today's way: links and modes lost).
A tarball written under `/tmp` in the sandbox and then `down`
(written twice. It needs the space in the sandbox, and a failed run leaves it there).
`tar -czf` (the default level: twice the time of `-1` here for 4 per cent less). zstd
(not in the base image, not on macOS).
A volume (a driver and a daemon, refused as not universal).
`up` of the tree as today's restore (keeps modes but not links: `find -L` follows them).
A hash over mtimes, or `stat` for it (GNU `-c` against macOS `-f`, for a value that says nothing about a change).
Setting a damaged archive aside as a cache's is (for a persisted directory the user gives up the copy, not oshbx).

### 7. The cost of a failure

| | `persist` | `cache` |
|---|---|---|
| Directory gone, empty or a link at a save | With an archive, it stays and the warning gives `oshbx rebuild <dir>`. Without one, oshbx says nothing | same |
| Save fails at the end of a session | Warn with `oshbx pull <dir>`, `oshbx discard <dir>` and `oshbx discard --state <dir>`; go on | Warn, go on |
| Save fails before a replacement | Refuse the replacement, exit 1, same names | Warn, replace |
| Save fails inside `oshbx discard` | One line, `the last copy stays`; no command; go on | same |
| Archive damaged, or the upload or unpack fails | Remove the sandbox, stop; entry stays; the error names `oshbx discard --state <dir>` | Delete the entry, warn, go on |
| Fewer entries than the archive lists | Remove the sandbox, stop; same error | Delete the entry, warn, go on |
| Saved on another platform | n/a | Not restored; `mise install` runs again |

`oshbx pull <dir>` tries the save again.
`oshbx discard <dir>` gives up what changed since the last copy.
`oshbx discard --state <dir>` gives up every saved directory of that sandbox too.
A sandbox without `tar` or `gzip` can't save, and the message says to add the missing one to the image of the sandbox.

### 8. mise: a cache and a command after each push

`plugins/mise/plugin.conf`: `cache /sandbox/.local/share/mise/installs`, `after_push mise $TARGET`, `check_image mise`.
The cache holds `installs/`, where mise puts the tools.
The first `mise install` of a new sandbox makes the shims again, since they aren't cached.
It makes the alias links of `installs/` again as well, whose targets are the same.
That leaves the hash unchanged, and the session that follows saves nothing.
`oshbx_mise` in `plugins/mise/sandbox.sh` gets the check that `mise_push_post` does on the host today
(one of `mise.toml`, `.mise.toml`, `.mise/config.toml`, `.config/mise.toml` in the directory)
and returns when there is none.
A replacement sandbox starts with the tools of the repository.
`mise install` finds them and has nothing to do.
The cache is per sandbox and platform, so a tool built for another libc is never restored.
That matters because mise treats a present `installs/<tool>/<version>` as installed without checking the platform.
The page of mise says where the archive is.
It says that the archive grows with the tools of the repository
(about 350 MB for the tools of this repository's sandbox).
It also says which file to remove to drop it.
`oshbx discard --state <dir>` would give up every saved directory of that sandbox,
the sessions of its harnesses included.
The page also shows the two drop-ins that change its network rules.
One is a `*.yaml` of `mise.d/` that adds a rule.
The other is `10-reset.conf` of `mise.d/` with `network` alone, followed by `20-mine.yaml`,
a copy of the entries of the plugin's own file that the user keeps.
Their keys start with `mise_`.

*Why not:* a copy of the host's installs (built for the host's platform).
The download cache alone (the install step would run again).
A size cap (the tools are what the repository's config lists, and a save gives the size).

### 9. Refusals of the conf

- A path of `persist`, `cache`, `copy` and `mount` is canonical, without a `.` or `..` segment,
  an empty segment or a trailing slash.
  A `..` in `persist` would write the archive outside `<sandbox>.state/`.
- `persist` and `cache`: below `/sandbox`, and never `/sandbox` itself.
  A directory is never both, and never twice for one directory (the second plugin is named with the first).
  It is never one in another, nor in a directory a conf mounts.
  Nor is it one that contains it (an archive would be put back over the volume): the two lines are named.
- `copy`: after the expansion, the source is a directory below the home directory.
  It is never `~` itself, and never one of `~/.ssh`, `~/.gnupg`, `~/.aws` and `~/.password-store`.
  It is also never the configuration folder of OpenShell
  (`$XDG_CONFIG_HOME/openshell`, wherever that is), the configuration folder of oshbx or the folder of its state.
  It is never outside the home directory, and never a directory that contains one of them
  (the whole `~/.config` contains OpenShell's).
  A link in the path of the source is followed first (`cd -P`), so a link to `~/.ssh` is `~/.ssh`.
  A refusal prints the line, the source as resolved, the drop-in when it is one, and `oshbx plugins disable NAME`.
  The destination is below `/sandbox`.
  An entry is a name alone: `cp_follow` runs `find -L "./$ENTRY"` from the source, so `../../.ssh` would copy the store.
- `diagnose`: `http` or `https`, at an address that is a literal: IPv4 in `127/8`, `10/8`, `172.16/12`, `192.168/16`,
  `169.254/16`, or IPv6 `::1`, `fe80::/10`, `fc00::/7`.
  A name is refused: what it resolves to isn't the plugin's to say.
- `clean FN`, `after_push FN`: `oshbx_FN` in the `sandbox.sh` of the plugin
  or in a `*.sh` drop-in of its drop-in directory.
  `FN` is the plugin's name (`-` as `_`) or that name, `_` and more,
  so that a plugin `open` can't call `oshbx_opencode_clean`.
  The function must exist.
- `instruct TEXT`: the text can't hold `'''`, which would end the string Codex embeds it in.
  It can't hold a control character either, tab excepted.

A link inside a copied directory is followed, as `cp_follow` does for the hooks today:
a configuration directory that links into a dotfiles repository is common.
The rule is on the source; what a copy brings is bounded by the wants, which show the line.

`clean` is strict (a failed removal would leave a planted file in place) and its error says to run the command again
or `oshbx plugins disable NAME`.
`after_push` prints what the sandbox said and warns.
A missing `copy` source warns at the push.
`oshbx diagnose` notes it too: a user who expected a configuration to arrive is told why it didn't,
where they look and when it happens.
`oshbx_copy_in` keeps its silence for the hooks that call it.

### 10. Instruction lines: `instruct`, and one file per harness layer

`instruct TEXT...` may repeat.
`conf_load` appends `plugin<TAB>text` to `OSHBX_INSTRUCT` for each line, in load order.
When `chain_stages` stages the directory of a layer whose plugin has a `harness` line,
it writes `oshbx-instructions.md` there.
For each plugin with lines, the file has a heading `## <plugin>` and under it the lines,
with a blank line before and after them.
The file is empty when no plugin has a line.
It is written before the staging directory is hashed, and the label `oshbx.inputs` changes with it.
A changed line builds a new image, and the sandbox under the old image is replaced.
When plugins that are on have lines and no layer of a harness is staged
(`from=`, `template=`, or a harness without `image/`), oshbx warns once.
The warning says that no agent gets the lines.
It also says what skips the layer, the file of that harness on the host where such lines go
(`/home/me/.config/opencode/AGENTS.md` for OpenCode).
The drop-in that would end the lines is named too (`<name>.d/10-no-instruct.conf` with `instruct` alone).

Each bundled harness delivers the file its own way, in its Dockerfile.
OpenCode copies it to `/etc/opencode/`
and lists `/etc/opencode/oshbx-instructions.md` in the `instructions` of `opencode.jsonc`, after `sandbox.AGENTS.md`.
Claude Code gets `/etc/claude-code/CLAUDE.md` as the text of oshbx followed by the file.
The `COPY` of the link to `sandbox.AGENTS.md` becomes a concatenation of the two staged files.
Codex gets the same concatenation inside the literal string of `/etc/codex/requirements.toml`,
where its Dockerfile already embeds `sandbox.AGENTS.md`.
A harness without a layer doesn't deliver the lines.
The page on writing a plugin says so.

`docker-mcp` brings `instruct Save the files that an MCP tool gives you under /mnt/mcp-downloads.`,
which its page and the page of OpenCode used to hand to the user because `docker-mcp` sorts before `opencode`
and couldn't write into its layer.
It also brings a second line,
`instruct The user can't open /mnt/mcp-downloads: to show them a file, copy it into the checkout.`, because agents kept
pointing the user at a directory only the sandbox has.
The text of oshbx states the rule for every path: the user is on the host and sees only the checkout.
It names none: a path belongs to the plugin that mounts it, which may be off.

*Why not:* a key per harness (`claude_line`, `opencode_line`, `codex_line`:
three grammars in every plugin that has something to say).
A hook (code on the host for a line of text).
Appending in the sandbox at each session (the agent can edit a file in its HOME, and `/etc` is root's).

### 11. docker-mcp and network rules: an open default, drop-ins of the user's, and no YAML reader

**The default is open.**
The profile keeps `allow_all_known_mcp_methods: true` and no rules, as its spec says.
The default is open so that nothing "doesn't work" on the first run.
What it costs is said where the user can read it: the wants print `mcp: every tool` under `profile mcp-gateway`,
and `oshbx plugins wants docker-mcp` shows them at any time.

**The endpoint has no address pinned.**
The profile names `host.openshell.internal`, port 8811, path `/mcp`, protocol `mcp`, enforcement `enforce`,
and sets no `allowed_ips`.
OpenShell lets an endpoint with an exact host connect to private addresses without it, and pins that host alias itself,
per driver.
A pin on the bridge of Docker (`172.17.0.1/32`, what the profile had) works on one machine out of many.
Port 8811 is a requirement the page states.
The gateway's default transport is stdio,
and 8811 is the port it falls back to for a TCP transport started without `--port`.
The page says to run it with `--transport streaming --port 8811`.
It also gives two facts a user needs.
The gateway listens on every interface of the host unless `--host` says otherwise, and the token guards the port.
The gateway makes a token and logs it when `MCP_GATEWAY_AUTH_TOKEN` isn't set.

**A user who wants the gateway's own tools gone writes a drop-in.**
OpenShell concatenates the rules of a provider and those of the sandbox's policy,
and a matching deny applies over any allow. the documented way to restrict a vendor profile's endpoint is a policy entry
of one's own with the same endpoint and binaries.
The README of `docker-mcp` shows `docker-mcp.d/gateway-tools.yaml`, a drop-in of the plugin in the configuration folder.
Its entry gives the host, port, path and protocol of the profile, its enforcement and its three binaries.
It also gives a `deny_rules` list of `tools/call` for the nine tools the gateway adds to itself
(`mcp-find`, `mcp-add`, `mcp-remove`, `code-mode`, `mcp-exec`, `mcp-config-set`, `mcp-create-profile`,
`mcp-activate-profile`, `find-tools`).
It turns on with the plugin and goes off with it, and it doesn't need a plugin of the user's.
It is a file a dotfiles repository keeps. oshbx assembles it as any fragment and refuses nothing.
`openshell policy lint` and a call through the gateway are the check, in CI,
where the gateway's image runs without a pin.
The CI test also runs the entry without its `binaries`,
to learn whether OpenShell scopes a deny that overlaps a provider's endpoint without them.
The page keeps the three, which the spec gives.
The README also gives the gateway's own switch, `docker mcp feature disable dynamic-tools`.
An allowlist still needs the profile, which is one file.
That stays a copy of the plugin that replaces it whole, and the page says that the copy stops following upstream.

**Network rules are the same for every plugin.**
A `*.yaml` drop-in is one more network fragment of the plugin, assembled after its `network.yaml` in name order.
`network` alone in a `*.conf` drop-in leaves the plugin's own file out and keeps the `*.yaml` drop-ins.
Replacing or removing one entry alone isn't possible.
An entry declared in two fragments is what the existing check already refuses
(`the key X is in two network fragments: A and B. Rename it in one of them`),
and the list of fragments now holds the drop-ins.
To change one entry, a user resets the rules and writes the file they want.
A profile or an image layer has always asked for that.

**No YAML reader, and none added.** oshbx joins the files of a plugin's rules and cuts no YAML.
`openshell policy lint` judges the result.
`yq` would be the tool, and it is refused as a dependency.
On Debian and Ubuntu `apt install yq` installs the Python `yaml-q`, another program with the same name.
The packages of oshbx are of no architecture, and a dependency on the Go one can't be expressed where users install it.
A private copy fetched by oshbx, or a binary vendored in the package, is a change of its own.
The hand-rolled reads that exist remain as they are, and the design adds none.
They are the `id` of a profile (`awk`) and the `resource_version` rewrite before `openshell profile update`
(`grep` and `sed`).
The others are the duplicate-key check (a regex over keys indented by two spaces) and the two greps.
Those greps keep `network_policies` out of the base and `network_middlewares` out of a fragment.
`openshell policy lint` and `openshell profile lint` stay the authority on whether a file is valid.

**The risk of a copied entry, at its size.**
The entry gives the endpoint as the profile does.
It stops matching only when the bundled profile changes its host, port, path, protocol or enforcement,
which no release has done.
That would break every installation at once, drop-in or not.
The page says that the entry follows the profile.
A unit test extracts the entry from the page and compares it with the bundled profile.
That way the two never drift apart in a release.
A cleaner fix belongs to OpenShell: let a policy entry name the endpoint of a profile by id.
That is a suggestion to raise there, not something oshbx can build.

*Why not:* deny rules in the bundled profile.
The management tools are what some users turn the gateway on for.
A default that hides them is the "why doesn't it work" this default exists to avoid.
A drop-in that merges into the profile (it's a plugin's own file, and YAML isn't merged line by line).
A replace of one network entry by a drop-in (it takes a YAML reader on the host, and reset covers it).
A new OpenShell feature (the composition exists) and `yq` (the name clash above).
A warning at assembly when a deny entry matches no endpoint is refused as well.
A renderer of the entry from the profile is refused too (a feature for one page alone, unnecessary with the unit test).
Both would take a YAML parser on the host.

### 12. The plugins that convert

| Plugin | `plugin.conf` | `plugin.sh` | `sandbox.sh` |
|---|---|---|---|
| claude | `harness`, `persist /sandbox/.local/share/claude`, `clean claude_clean`, `copy ${CLAUDE_CONFIG_DIR:-$HOME/.claude} /sandbox/.local/share/claude CLAUDE.md rules settings.json agents commands skills hooks`, `check_image claude` | removed | new: `oshbx_claude_clean` |
| codex | `harness`, `persist /sandbox/.local/share/codex`, `clean codex_clean`, `copy ${CODEX_HOME:-$HOME/.codex} /sandbox/.local/share/codex config.toml AGENTS.md skills`, `after_push codex_trust $TARGET`, `check_image codex` | removed | new: `oshbx_codex_clean`, `oshbx_codex_trust` |
| opencode | `harness`, three `persist`, `clean opencode_clean`, `copy ${XDG_CONFIG_HOME:-$HOME/.config}/opencode /sandbox/.config/opencode AGENTS.md agents cli.json commands dcp.jsonc opencode.jsonc`, `check_image opencode` | removed | new: `oshbx_opencode_clean` |
| github | `after_push github_git`, `check_image gh` | removed | new: `oshbx_github_git` |
| skills | `clean skills_clean`, `copy ~/.agents/skills /sandbox/.agents/skills` | removed | new: `oshbx_skills_clean` |
| docker-mcp | `mount docker-mcp-downloads /mnt/mcp-downloads ro`, two `instruct`: `Save the files ... under /mnt/mcp-downloads.` and `The user can't open /mnt/mcp-downloads: ...`, `diagnose http://127.0.0.1:8811/health ...` | removed | none |
| mise | `cache`, `after_push`, `check_image` | removed | `oshbx_mise` gains the config check |
| docker, podman | `driver docker` / `driver podman` | kept: `DRIVER_BUILD_ARGS`, the `diagnose` hook | none |
| pass, keychain-macos, secret-service-linux, openspec | `description` | kept | kept |

The conf of each plugin contains a one-line `description`, which the completion shows beside the name of a harness.
No `format` line and no `version` line exist: nothing read them.
The brace lists of the hooks become plain words in the POSIX `sandbox.sh` of each plugin.
The mise warning becomes the generic warning of a failed `after_push`, which prints what the sandbox said.
`oshbx_mise` prints the hint to run `mise install` inside the sandbox when the install fails.
The hint remains in the plugin.
`oshbx_codex_trust`, when it can't trust the directory, says that Codex will ask at each session whether to trust it.
It also says how to trust it by hand.
The warning of the failed `after_push` contains that.

### 13. Smaller changes in the same code

Each is a problem found while using the tool today, in a file this change touches.
Each has its test.

- `plugins`: `config_set` replaces a line where it is and keeps its comment above and at its end
  (the lines are rebuilt without the key, in place).
  It leaves out a word that is no name and says so.
  `wants NAME...` prints the wants.
  `disable` drops the name from `GROUP=` lines, `default` included, and removes the record of the trust.
  It deletes from OpenShell the provider and then the profile of a plugin that brings one (it says what it removed.
  It also says that the saved state of the plugin stays and comes back when it is turned on again.
  A failure warns with the two commands), and removes from `profiles.sha256` the lines of the profiles of the plugin,
  writing nothing when it holds none.
  The next session then doesn't stop for `oshbx setup`.
  `plugins GROUP default NAME` checks the group before it checks that the plugin is on.
  `enable` refuses a directory with none of the six files, and a name that is a word of the command,
  before the question.
  The stop on such a directory gives `oshbx plugins disable NAME`.
  A stop on a name of the `plugins=` line that is not allowed says to edit that line of `config` and gives its path.
  `on already` is said for a plugin that is on and trusted alone.
  The overview sorts on first, the default first in its group, then by group.
  It computes the widths of its columns from the longest value.
  A drop-in directory, a directory that is no plugin and a word that is no name don't get a line.
  It says when the plugin of a drop-in directory doesn't exist and when it left a word out.
  It gives the two last columns in its header and ends each line with the tier, the trust
  (`trusted`, `changed`, `untrusted`, `-`) and `+ N drop-ins`.
- `read_config` stops on a key that is there twice, naming the key and the file.
  `oshbx plugins enable`, `disable` and `default` stop the same way and leave `config` as it is.
- `run_hook` runs `"$fn" || die "the ${hook} hook of ${OSHBX_PLUGIN} failed"`.
  `credential` is read by its status (next bullet), and `capture_hook` warns as it does.
- `credential VAR` returns the status of the hook, and `setup.sh` reads it.
  Status 1 gives none (the placeholder when the credential is optional, a stop otherwise).
  Status 2 is the plugin's own after its remedy.
  Anything else stops with the plugin, the credential and the profile.
  `pass_credential` returns 1 for a missing entry and 2 for a `pass show` that fails.
  `keychain-macos` and `secret-service-linux` make the same distinction.
- `plugin_group` accepts `function` before `<name>_credential()`.
- `compute_driver_mounts_json` builds its JSON with `jq`, so a target with a backslash or a quote is sent as it is.
- `diagnose` ends with the line `a check failed`.
  It runs `pick harness` and `pick credential` as a session does and reports what each stops on.
  It reports a failure when a profile that is on gives a credential it needs
  and no credential plugin is on. docker-mcp alone, whose credential is optional, passes.
  For each `copy` line of a plugin that is on whose source is missing, it gives a note that never makes it fail.
  The messages print plugin names, never `<placeholder>`.
- In the entry point, a first word that is neither a command, a harness nor a directory says so and prints the usage.
  `help` is a command, and it prints the usage to stdout even in a repository with a directory of that name.
  `oshbx codex` with `codex` off says so and gives `oshbx plugins enable codex`
  (unless a directory of that name is there, which gets a session in it, as today).
  A plugin that is no harness says it doesn't start a session.
  `discard` saves first.
  `discard --state [dir]` skips that save and removes every saved directory of the sandbox.
  The usage has a line per command, `-v` in the first line, and the line of the command first when its words are wrong.
- For the completions, the bash script tests `${#before[@]}` before it reads the last word.
  `discard --state` is among the words that take a directory.
  After `plugins enable` come `--yes` at the first place and the plugins that are off
  (the completions hash nothing), and after `disable` those that are on.
  `wants` gets every plugin, and `GROUP default` every plugin of the group.
  A harness comes with its description, the `description` line of its conf, in zsh and fish.
  `--state` has a text of its own; the text of `plugins` says "the plugins," the one of `discard` what it does.
- `halt` opens the lock of a sandbox in the braced form, as `sync_lock` does.
  When it can't, it warns with the remedy and goes on to the next sandbox.
- `forget_state` skips `<sandbox>.sync.lock`:
  it runs under the sync lock on descriptor 7 and must not unlink its own file.
  The session locks (`<sandbox>.<harness>.<pid>.lock`) still go, as they do today.
- The profile gate of `setup` and the profile check of `diagnose` name each profile that changed or is new.
- A sandbox without `tar` or `gzip` gets a message with the missing one and the two ways out.
  One is to add it to the image of the sandbox.
  The other is to end what a plugin persists with a drop-in holding `persist` alone,
  which the message gives (`<harness>.d/10-no-persist.conf`).
- `docs/src/configuration.md` shows a `config` whose default harness is on,
  and `commands.md` describes `discard` as it behaves: it forgets the sandbox and keeps its tree under a git ref.
- `writing-a-plugin.md` gives descriptors 7 and 9 and says that a hook closes them for a process that keeps running
  after the command.
  It also says that a layer builds on the daemon of the host.

### 14. The registry path this leaves open

A plugin is a directory with a `plugin.conf`.
The wants and the hash of the files that `plugin_files` lists are computed from those files without running them.
They are everything a user must agree to.
A registry then doesn't need a new format.
An entry is a git URL whose root holds the files.
To install is a fetch plus `plugins enable`, and an update is safe to the degree trust is: a changed file asks again.
Publisher authenticity, names and collisions, and a `needs` key remain open on purpose.

The next two points are decided now so that nothing moves later, and built with the registry alone:

- An imported plugin goes to `${XDG_DATA_HOME:-$HOME/.local/share}/oshbx/plugins/`,
  never to the configuration folder. oshbx rewrites it at an update.
  A dotfiles repository keeps a user's own plugins, not fetched ones.
  It loads after the bundled plugins and before those of the configuration folder.
  A directory of the configuration folder replaces it.
  Until then the place doesn't exist and `plugin_dir` knows two.
  Its drop-in directory stays in the configuration folder, beside the others.
- An imported plugin gets the question and the record, as a plugin of the configuration folder does.
  It comes from someone else, and the user reads what it asks for before it runs.
  Nothing else of the trust changes, and the record may gain a source then (the git URL).

## Risks / Trade-offs

- [Trust is a question for the plugins of the configuration folder.
  It is asked before a sandbox exists] -> A plugin with `plugin.sh` runs as the user once trusted, as today.
  A bundled one is trusted with oshbx, whose code runs unasked as well.
  The wants of a bundled plugin are shown when asked for alone, by `oshbx plugins wants NAME`,
  and the overview gives the tier.
  Host sandboxing stays a non-goal.
- [A drop-in changes what a plugin does] -> For a plugin of the configuration folder it is hashed with the plugin.
  It is printed in its wants as well, before the plugin is turned on and after any change.
  For any plugin the overview says how many there are and `wants` shows them.
  A drop-in never changes what a plugin is, and it doesn't run code on the host.
- [A stream can end early or be corrupted on the way] -> The host lists the archive
  and compares the number of entries with the probe.
  A mismatch is a failed save or restore with the rules of decision 7.
  `sandbox exec` reports an output delivery failure as exit 74, which the host treats as a failure.
- [Time and space of a save] -> The hash gate makes a save rare: one per change.
  The probe reads every byte (`cksum`, 0.6 s warm on 1.1 GB) at each pull.
  After a change, the mise directory here takes 16 s to pack and 349 MB on the host, per sandbox and platform.
  A sandbox without `tar` and `gzip` can't save: the message says which one is missing and where to add it.
  The page of mise says how big the archive gets and which file to remove.
- [Modes under a umask] -> GNU tar, bsdtar and busybox tar all apply the umask of the extracting user,
  busybox even with `-p`, so `unpack` runs under `umask 0`.
  Sockets are left out with a count, FIFOs and links travel.
- [A change of mode alone isn't saved] -> The hash doesn't read the mode (`shortcut:` in the probe).
  A tool that only changes modes between two saves loses them at the next replacement.
  When the content changes, everything is saved.
- [A link inside a copy source is followed] -> As the hooks' `oshbx_copy_in` follows it today.
  The refused directories are refused as sources.
  A link under a source that leads into one isn't detected: what a copy brings is bounded by the wants,
  which show the line.
- [The cache contains what the agent left] -> The agent of the session can write the tools directory,
  as any persisted directory.
  Saved state is data, as untrusted as what the agent prints.
  A cache is restored into the sandbox of the same repository, which is where it came from.
- [The token is arch and libc] -> Sandboxes that share a token may differ in other ways,
  as fresh installs of the same platform can.
  That is the guarantee mise gives on a fresh install, and no less.
- [The instructions of plugins sit beside the harness's own text] -> They come after the text of oshbx,
  each under the heading of its plugin.
  A changed line replaces the sandbox with the image.
- [A network drop-in adds and resets, it doesn't edit] -> To change one entry of a plugin's rules,
  a user drops them all.
  They write the file they want, as for a profile or an image layer.
  An entry declared twice is refused with both files named, so nothing is shadowed by accident.
- [A deny entry of the user's goes stale] -> Only when the bundled profile changes its host, port, path,
  protocol or enforcement: no release has.
  It would break every installation at once.
  The page of docker-mcp says that the entry follows the profile, and a unit test compares the two.
  A way to name a profile's endpoint by id is a suggestion for OpenShell.
- [The hand-rolled YAML reads stay] -> `yq` is refused as a dependency because of its name clash (decision 11).
  The reads that exist are covered by tests and by `openshell profile lint`, and the design adds none.
  The wants give the file of the network rules, not each host.
- [The gateway test needs the gateway's image, a docker socket and egress] -> It runs in CI alone.
  It fails before its first test where the image can't run,
  as the other gateway files do where no gateway is registered.
  The CI runner also installs zsh and fish, and the completion tests run under the three shells there.
- [About 310 fixture call sites and 139 `write_plugin` fixtures change] -> The helpers change once
  (`stub_harness` writes a conf, `write_conf` and `write_drop_in` are added, `config_plugins` records trust).
  A fixture that declares in `plugin.sh` moves the line to a conf.
  The suite is the check.

## Open Questions

- The label for a libc that is neither musl nor glibc
  (`other` today): it can be split later without changing a saved entry's name.
  That is because an entry is restored only on the token the sandbox reports.
- Whether to refuse a link inside a copy source whose target is a refused directory.
  It would take a walk of the links at every push.
  Until a plugin needs it, the conf, the wants and the tasks are unchanged.
- Whether the deny entry of docker-mcp needs its `binaries` when it overlaps the endpoint of a profile.
  CI tries it without them (task 7.4).
  The page keeps them until that answer is known.
