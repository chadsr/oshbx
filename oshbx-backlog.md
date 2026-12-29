# oshbx backlog

The issues of `oshbx-issues.md`, written by another agent, checked by five reviewers on HEAD `481b11c` (2026-12-28).
The runtime claims were reproduced against the mock `openshell` unless one says READ.
This file lists what the change `oshbx-dropin-model` does **not** take.
See its `tasks.md` for what it took:

- #8 (drop-ins of a bundled plugin are asked for and recorded) and #6 (a profile replaced by a drop-in)
- #16 (a layer of a drop-in), #17 (the base has a drop-in directory) and #18 (`credential VAR PATH`)

The size S is under about 30 lines.
Code items also need their requirement and scenario first, then a test named
after them in `tests/<spec>.bats` (`AGENTS.md`).

## P0, must: don't lose work, don't trust silently

- **#5 · `docker-mcp` allows every gateway tool as it comes**: by design, and the design is the maintainers' call.
  `bundled-plugins/spec.md:692-696` says the profile SHALL come without `rules` or `deny_rules`.
  It is the one bundled plugin that is turned on without a question.
  It gives the agent container starts on the host daemon.
  Fix if the SHALL is revisited: deliver the documented deny entry as `plugins/docker-mcp/network.yaml`.
  Use a key other than `docker_mcp_gateway_tools`,
  or the reader of the docs page stops with the error "in two network fragments" at `lifecycle.sh:382`.
  Update the spec, `docs/src/plugins/docker-mcp.md:95-137` and the README too.
  With `oshbx-dropin-model`, a user who wants an allowlist replaces the profile with `docker-mcp.d/profile.yaml` instead
  of forking the plugin.

### P1, should

- **#10 · `plugins enable` takes a `plugin.sh` that doesn't parse**: valid, reproduced.
  `enable --yes` prints `enabled`.
  Then every command but `plugins`, `ls` and `halt` stops with bash's error alone,
  which gives neither the plugin nor `plugins disable`
  (`plugin.sh:22` sources it, and `:916-917` prepares only the conf).
  Fix: in `plugin_prepare`, next to the loop for the `*.sh` drop-ins (`plugin.sh:107-113`),
  add `bash -n "$dir/plugin.sh"`.
  On a failure, `die` with the plugin, what bash said and `oshbx plugins disable`.
  S, one test under the requirement `A plugin oshbx refuses`.
- **#13 · The bash completion prints an error on TAB**: valid, reproduced.
  `completions/oshbx.bash:108` reads `before[-1]` of an empty array,
  so every position from the second word prints `bash: before: bad array subscript`.
  `tests/shell-completion.bats:34` hides stderr with `2>/dev/null`.
  Fix: a skip flag instead of the pop (`:107-112`), and make `completed()` capture stderr.
  3 lines.
- **#12 · `oshbx halt` needs a boot hook that nothing delivers or checks**: valid.
  `commands.md:93` asks for a systemd unit or a LaunchAgent and gives none.
  A sandbox that ran before a reboot comes back Ready and idles.
  Fix: about ten lines in `commands.md` give the unit and the plist.
  In code there is nothing to do, since no package can enable a user unit.
  A `diagnose` line is out too: the session is invisible from outside.
- **#21 · A tarball uninstall leaves the completion in `~/.bashrc`**: partly valid, reproduced.
  `docs/src/install.md:85` puts `source <(oshbx completion bash)` there unguarded.
  `install.md:69` and `uninstall.md:20` remove the fish file alone.
  Every shell start then prints `bash: oshbx: command not found`.
  The list's `completion --install` is over-sized (it edits rc files and contradicts `command-interface/spec.md:144`).
  Fix: guard the line (`command -v oshbx >/dev/null && source <(oshbx completion bash)`)
  and add a bullet to "What stays" in `uninstall.md:34-46`.

#### P2, could

- **#15 · `copy` refuses an XDG or harness configuration folder outside `$HOME`**: valid, reproduced.
  `plugin.sh:477-478` allows `$home/*` alone, so `push`,
  `plugins wants` and `enable` stop with "run 'oshbx plugins disable opencode'" when `XDG_CONFIG_HOME`,
  `CLAUDE_CONFIG_DIR` or `CODEX_HOME` is outside the physical home.
  `plugin-api/spec.md:570-577` contradicts `configuration/spec.md:190-199`.
  Fix: `conf_copy_src` (`plugin.sh:473-488`) accepts the roots `$HOME`, `${XDG_CONFIG_HOME:-$HOME/.config}`,
  `CLAUDE_CONFIG_DIR` and `CODEX_HOME`, with the containment check kept.
  A scenario in `plugin-api`, and a line at `writing-a-plugin.md:205`.
  S.
- **#20 · A hook that handles its own failure under `set +e` gets a false ERROR**: valid, reproduced.
  `oshbx:147-148` traps ERR with `set -E`,
  so a bare failing command prints "the push_post hook of mine failed" on a run that exits 0.
  Fix: one sentence at `writing-a-plugin.md:77` (handle a failure with `cmd || rc=$?`), or one line at `oshbx:147`.
- **The reviewer's find, next to #20: errexit stays off after such a hook.**
  `set +e; false; return 1` prints the ERROR twice, the later hooks run and the exit status is 0,
  because `run_hook_one` (`plugin.sh:1185-1196`) doesn't restore `set -e`.
  Fix: save and restore it around the call.
- **#11 · No way out of the layout before #48**: partly valid, and only for installs made from Dec 16 to Dec 21.
  A leftover `~/.config/oshbx/plugins/pass` link shadows the bundle and is asked for trust after every upgrade.
  `prune` points at a `pull` that answers "nothing to pull" (`sync.sh:449`).
  Fix: a section "from a version before the readable names" in `docs/src/troubleshooting.md`.
  It says: pull with the old version first, `oshbx halt && oshbx prune`,
  and remove the `agents/` and `plugins/*` links and `~/.local/state/oshbx-sync/osb-*`.
  The hint comes only when the name matches `SANDBOX_NAME_PATTERN`.
  No cleanup command.
- **Nits, 1 to 3 lines each, all reproduced:** a refused conf says `oshbx plugins disable odd` for a plugin never on
  (`plugin.sh:208-211`, add the hint only when `is_on`).
  `ls` without a gateway prints two errors without a remedy
  (append `(run 'oshbx diagnose')` at `oshbx:413`, `:433`, `sync.sh:505` and the tests that pin it).
  `ls` prints names and annotations from the gateway without `clean`
  (`gsub("[[:cntrl:]]"; "?")` at `oshbx:410`, `sync.sh:501`).

#### Docs only

- `docs/src/plugins/docker-mcp.md:174`: "the gateway is down" is also "or bound to docker0 alone."
  `:176` can give the `diagnose`-alone drop-in as the retarget (#14).
- `writing-a-plugin.md:534-538`: a link under `image/` is followed and its target hashed.
  A layer that links to a live file then asks again on every edit (#9, copy the file instead).

#### Won't: by design or wrong, and nobody looks again

- **#22** `oshbx ls` has no header.
  It has no order either: the TSV is the spec (`sandbox-lifecycle/spec.md:468-470`), a test asserts the trailing tab,
  and `uninstall.md:10` consumes `cut -f1`.
  A header breaks that loop.
  At most `| LC_ALL=C sort` at `oshbx:423`.
- **#9** as a code change: the record hashes what enters the image, links followed
  (`compute_driver.sh:68`, `lifecycle.sh:66`), and data under `image/` isn't inert.
  The list's fix would let `image/*.json` and the ask rules change unasked.
- **#14** the `diagnose` line probes `127.0.0.1`: the spec says so.
  A `diagnose`-alone drop-in retargets it.
  Probing the sandbox's `host.openshell.internal` takes more than a one-liner.
- `plugins=` on one line (`configuration/spec.md:29`).
  `sync.lock` stays after `prune` forgets
  (`sync.sh:474-475`: unlinking while holding fd 7 lets the next command lock another inode).
  `keychain-macos` first in the hint on Linux (alphabetical, and `pass` works everywhere).
  `filter.*.clean` honoured in the sandbox (`sandbox.sh:5-7` turns off hooksPath and fsmonitor alone).
  The short names of the core's helpers (`clean` is public, and `writing-a-plugin.md:80-86` says to prefix).
- Wrong: `pull.sh:761` `-- <file>` is a placeholder in the prose.
  `docs/src/plugins/opencode.md:59-60` already says the copied configuration has its keys.
  `README.md` in `copy_diff` is a file that differs (`plugin-trust/spec.md:80-81`).

#### Opened by `oshbx-dropin-model`

- A base of your own (`bases/<name>/` through `base=`) and the drop-ins of the base build without a question
  and without a record.
  The change leaves that alone, since a base has no command that asks today.
  The record needs a place to ask, a question at `oshbx setup` (with a `--yes` it lacks) or a command of its own.
  Its own change.
- Keys of the conf on the base (`instruct`, `copy`, `persist`):
  today they belong to a plugin's drop-in directory and turn off with the plugin.
  An `instruct` line of the base would also need a path to the agent:
  only the layer of the harness writes the instructions file.
- A profile merged with the plugin's: oshbx doesn't cut YAML, and the drop-in replaces whole.
- The `*.yaml` of the base's drop-in directory covers rules of none of the plugins.
  The `plugins.d/` the list proposed for #17 isn't needed.
- Found by the reviews after the archive, each with the fix and the scenario it needs first:
  - The drop-in directory of the base doesn't check its files.
    A directory named `x.yaml` makes `oshbx rebuild` exit 1 with no ERROR line,
    and a `README.md` or `10-tools.yml` is ignored without a word.
    Fix: `network_fragments` stops on a `*.yaml` that is no regular file and warns on any other name.
    Scenario "A drop-in directory of the base" under `sandbox-image`.
  - A credential file saved with CRLF gives the provider a value that ends in `\r`.
    Fix: `credential()` strips a trailing `\r`.
    Scenario "The credential hook" under `setup`.
  - The wants and the record show `credential A_KEY $KEY2` when the path comes through a variable,
    and the file read is the value of `$KEY2`.
    Fix: `plugin_wants` expands the second word again before its `->` line.
    Scenario "The wants of a plugin" under `plugin-trust`.
  - `oshbx plugins disable NAME` removes the provider its profile names, trusted or not:
    an untrusted `docker-mcp.d/profile.yaml` with `id: victim` makes it run `openshell provider delete victim`.
    The `profile.yaml` of a plugin of the configuration folder did the same before.
    Fix: `provider_remove` runs unless `trust_state` says `untrusted`.
    Scenario "Turned off" under `plugin-trust`.
  - Left as it is.
    A hard link in `~/.config` to a file of `~/.ssh` passes the check of the home.
    The record is hashed after the user's answer, so a file swapped during the question is recorded trusted.

#### The user's own tree (`oshbx-custom`), no oshbx change needed

- Copy `mise-config.toml`, `mise.lock` and `opencode.jsonc` into `toolchain/image/` instead of linking them: as links,
  every edit of the OpenCode configuration and every `mise.lock` bump stops every command
  until `plugins enable toolchain` (reproduced).
- The `cargo` entry of `toolchain/network.yaml` mostly repeats the bundled `mise_cargo`
  (`plugins/mise/network.yaml:86-100`).
  `go` and `hk` have no bundled entry and stay.
- The deny list (`docker-mcp.d/20-gateway-tools.yaml`) is valid for `openshell 0.1.14` (`policy lint`, offline).
  If #5 is delivered, drop it or rename its key.
- The keys `npm`, `uv`, `cargo`, `go` break the `<name>_<purpose>` form of `sandbox-policy/spec.md:11-19`.
  It isn't checked.
- Under `oshbx-dropin-model`: the toolchain half of the Dockerfile goes to `bases/alpine.d/image/` with its rules in
  `bases/alpine.d/*.yaml`.
  The jq merge goes to `plugins/opencode.d/image/` (`plugins/opencode/image/mcp-list:5` writes
  `/etc/opencode/opencode.json`, which the merge reads.
  It must build after the harness layer).
  `gateway-token` dissolves into `plugins/docker-mcp.d/` with
  `credential MCP_GATEWAY_AUTH_TOKEN ~/.local/state/docker-mcp-gateway/token` and a `*.plugin.sh` for the restart and
  the stamp.
