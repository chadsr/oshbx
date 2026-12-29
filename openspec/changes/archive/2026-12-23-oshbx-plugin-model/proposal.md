# Proposal

## Why

A plugin is bash that oshbx sources with every right of the user.
A plugin someone else wrote can't be told apart from a safe one. oshbx has no sanctioned way
for a plugin to keep a directory past the sandbox that fits tools: `oshbx_persist` saves plain files alone.
It drops every link and rewrites every mode, and a failed save fails the pull.
The first plugin to cache its tools would have managed host paths of its own.

A user who wants one line changed has to copy the whole plugin.
From then on the user doesn't follow upstream in any file of it.
A plugin can't add a line to the file its harness owns, and the docs print that line for the user to add by hand.

This settles the plugin model before plugins are shared.
Data is the default and host code is a trusted exception.
One archive flow handles everything a plugin keeps past the sandbox, and a user's changes are drop-ins.

## What Changes

- The declarations live in `plugin.conf`, a line-based file that oshbx reads and never sources.
  `plugin.sh` contains the hooks alone.
  A plugin that doesn't need host code has none.
- A plugin without `plugin.sh` doesn't run host code. oshbx does what its conf declares:
  it copies a host directory into the sandbox and runs a clean-up and commands there after a push.
  It also takes a line for the agent, an image check and a diagnose URL from the conf.
  Keys are `description`, `harness`, `driver`, `persist`, `cache`, `mount`, `copy`, `clean`, `after_push`,
  `check_image`, `instruct` and `diagnose`.
  A key oshbx doesn't know stops it.
  The file has no format line and no version line, since nothing read them.
- The core refuses a conf that goes too far.
  It refuses a persisted or cached directory outside the home of the sandbox,
  or one inside another or inside a mounted volume.
  It refuses a path that isn't canonical, and a copy of the home directory or of a secret store.
  It also refuses a copy of the configuration folder of OpenShell or of oshbx's own folders.
  A diagnose URL that isn't loopback or a private address is refused too.
- `persist DIR` and the new `cache DIR` save a sandbox directory as one archive under `<sandbox>.state/`.
  They save only when a hash differs from the last save.
  The hash is of the paths, sizes and contents of its files, and of the targets of its links.
  Links and modes survive.
  `cache` may be lost and is bound to the platform of the sandbox.
- A user's changes are drop-ins, as `systemd.unit(5)` has them.
  `plugins/<name>.d/` of the configuration folder holds `*.conf` drop-ins, whose lines add to the conf of the plugin.
  A key alone on a line resets it.
  `*.sh` drop-ins are sandbox code sent after the plugin's own.
  `*.yaml` drop-ins are network rules added after the ones in the plugin's own file.
  The line `network` alone drops the rules in the plugin's own file. oshbx doesn't edit one network entry:
  reset the rules and write your own.
  An entry declared twice is refused, drop-ins included.
  A drop-in adds and never changes what the plugin is.
  It can't take away what runs: a bare `clean`, `after_push` or `check_image` in one stops oshbx.
  Nobody edits or copies a released plugin to add a line.
  A directory with the name of a bundled plugin still replaces it whole.
- `instruct TEXT...`: a plugin on may add a line to what the harness tells its agent. oshbx gathers the lines into
  `oshbx-instructions.md`, each under the heading of its plugin.
  The layer of each bundled harness delivers the file to its agent.
  A changed line rebuilds the image.
  Where no layer of a harness is built, oshbx warns that no agent gets the lines.
  The warning says what skips the layer, and the file of the harness on the host where such lines go.
  It also says the drop-in that would end them.
  `docker-mcp` brings, in its conf, the lines its page used to hand to the user.
- `docker-mcp` keeps a profile with no rule against any tool of the gateway, and its wants say so.
  The profile gives the endpoint of the gateway without `allowed_ips`, which works wherever the gateway runs.
  The README shows `docker-mcp.d/gateway-tools.yaml`,
  a drop-in of the user's that denies the nine tools the gateway adds to itself.
  OpenShell applies it over the profile.
  It says that the entry follows the profile.
  It also says two things about the gateway: it listens on every interface of the host unless it is told otherwise.
  It makes a token and logs it when none is given.
- Trust: a bundled plugin is trusted with oshbx.
  A plugin of the configuration folder asks at `oshbx plugins enable`, which prints what it gets.
  It is recorded with a hash of the files oshbx reads of it, its drop-ins included.
  `y` or `yes` answers yes.
  Any other command stops when such a plugin that is on isn't trusted, or changed since it was.
  It gives every such plugin and what changed, with one `oshbx plugins enable` that takes every name.
  `oshbx plugins wants NAME...` shows the wants of any plugin.
  It exits with status 1 for a name that is no plugin or a plugin oshbx refuses.
- Bundled plugins run first, then those of the configuration folder, in name order within each,
  for hooks and image layers alike.
  The hook of a plugin runs with the lines of its conf.
  A plugin of the user's no longer has to be named to sort after a harness.
- The bundled plugins that don't need host code replace `plugin.sh` with `plugin.conf`: `claude`, `codex`, `opencode`,
  `docker-mcp`, `github`, `mise` and `skills`.
  `docker`, `podman`, `pass`, `keychain-macos`, `secret-service-linux` and `openspec` keep `plugin.sh` for their hooks,
  with their declarations in the conf.
  The mise plugin declares `cache /sandbox/.local/share/mise/installs`.
  A replacement sandbox then starts with the tools of the repository instead of downloading them again.
- `oshbx plugins`: a line of `config` is replaced where it is, with its comments.
  A word that is no name is left out, and oshbx says so.
  `wants` shows the wants of a plugin.
  `disable` drops a default that gives the plugin and forgets its trust.
  It deletes the provider and the profile of the plugin from OpenShell.
  It removes the profiles of the plugin from the stamp of the last setup,
  and the next session doesn't stop for `oshbx setup`.
  It says both what it removed and that the saved state of the plugin remains.
  `enable` refuses a directory that is no plugin.
  The overview puts the plugins that are on first and the default first in its group.
  It gives a line to plugins alone and shows the drop-ins, the tier and the trust.
- `oshbx plugins enable` takes `--yes`, for scripts,
  and refuses a second driver plugin and a name that is a word of the command, such as `enable` or `default`.
- `oshbx discard --state [dir]` forgets every saved directory of a sandbox too,
  and skips the save that `discard` makes first.
  The error of a restore that fails and the warning of a save that fails give it, with `oshbx pull`,
  `oshbx discard` and the directory of the repository.
- Fixes in the same code, each with a test: a hook that fails gives its plugin and the hook.
  The `credential` hook returns a status, and the placeholder comes only when the plugin gives none.
  `function name_credential()` counts, and the mount configuration is built with `jq`.
  `oshbx diagnose` checks both picks of a session and notes a copy source that is missing.
  It prints plugin names instead of `<placeholder>`, and ends with a line that says a check failed.
  `oshbx codex` with `codex` off says so and gives `oshbx plugins enable codex`.
  A word that is no command says so, the usage has a line per command, and `help` is a command.
  The completions work under bash and offer the plugins after `enable`, `disable`, `default` and `wants`.
  `oshbx halt` goes on past a lock it can't open, and `forget_state` keeps the sync lock file it runs under.
  The profile gate gives the profiles that changed, and the example `config` of the docs is one oshbx takes.
  A sandbox without `tar` gets the image to add it to, and the lock descriptors 7 and 9 are documented.
- Non-goals: an install or update command, a registry, `needs`, signing, and a merge of a profile or of an image layer.
  Also out are an edit of one network entry, a YAML parser on the host, an `after` key and sandboxing host code.
  A credential source per plugin, a size cap on a cache and a trust question for a bundled plugin are out too.

## Capabilities

### New Capabilities

- `plugin-trust`: the wants of a plugin of the configuration folder are shown and trusted before any of it runs.
  The trust is recorded with a hash and checked when the plugins load, and the plugin is asked again when it changes.
  A bundled plugin is trusted with oshbx, and `oshbx plugins wants` shows the wants of any plugin.

### Modified Capabilities

- `plugin-api`: `plugin.conf` is part of a plugin and is the only place of declarations.
  Drop-in directories with conf, sandbox and network drop-ins.
  `plugin.sh` contains hooks alone.
  The keys, their grammar and what the core refuses, `instruct` among them.
  Hooks and layers run bundled first, and the hook of a plugin with the lines of its conf.
  A failing hook gives its plugin.
  Plugins no longer get `up` and `down`.
  `check_image` and `diagnose` come from the conf, and a group is read from the conf.
  The lock descriptors of host code are documented.
- `sandbox-calls`: `sx_to` writes a stream of the sandbox into a file as it is,
  which is how an archive leaves the sandbox.
  The sandbox text includes the `*.sh` drop-ins.
- `sandbox-volumes`: a persisted or cached directory is saved as an archive,
  and only when a hash of its content differs from the last save.
  `cache` may be lost and is bound to the platform.
  The declarations are `persist` and `mount`.
- `sandbox-policy`: the rules come in load order, with the `*.yaml` drop-ins of a plugin after its own file.
  The line `network` alone drops the rules in the plugin's own file.
  A fragment may deny, on an endpoint a profile allows, what the profile has no rule against.
- `bundled-plugins`: mise, docker, podman, github and docker-mcp declare in `plugin.conf`.
  `github` brings the `sandbox.sh` of its command. mise caches its tools, and its page says where the archive is,
  which file to remove and how to add or drop its network rules. docker-mcp brings its instruction lines.
  Its profile gives the endpoint of the gateway without `allowed_ips`.
  The README gives the gateway's own tools with the drop-in that denies them, plus two facts about the gateway.
  The remedy of docker-mcp says that a gateway bound to another address answers the sandbox and not oshbx.
- `bundled-harnesses`: OpenCode, Claude Code and Codex declare in `plugin.conf`.
  What each removes, copies in and checks comes from its lines,
  and each layer delivers the instructions of the plugins to its agent.
  The command of Codex says when a checkout isn't trusted.
- `configuration`: the load order and the files a plugin may contain.
  The overview gives a line to plugins alone and shows the drop-ins, the tier and the trust.
  `config` keeps its comments when rewritten.
  `enable` asks a plugin of the configuration folder.
  It refuses a second driver, a name that is a word of the command and a directory that is no plugin.
  `disable` drops the default, removes the provider and the profile from OpenShell
  and removes the plugin's profiles from the stamp of the last setup.
  `default` checks the group first.
  A duplicated setting stops.
  A copy of the configuration folder on another machine doesn't need a step for a bundled plugin.
- `command-interface`: `oshbx plugins enable --yes`, `oshbx plugins wants` and `oshbx discard --state`.
  A usage per command.
  A word that is no command.
  A harness that is off gives `oshbx plugins enable`.
  `help` is a command.
- `shell-completion`: a harness is told by the `harness` line of its `plugin.conf`
  and described by its `description` line; the plugins after `enable`, `disable`, `default` and `wants`.
  `discard --state` is a word that takes a directory.
  The texts of `plugins` and `discard`.
- `sandbox-image`: the image check of a conf runs with the `image_built` hooks.
  The layers come in load order.
  The instructions file is part of a harness layer, and a warning says when no agent gets the lines.
- `sandbox-lifecycle`: `oshbx discard` saves first.
  `oshbx discard --state` skips that save and removes every saved directory of the sandbox.
- `diagnose`: the checks of both picks of a session, with a note for a copy source that is missing.
  The messages give plugin names, and the closing line is new.
- `setup`: the `credential` hook returns a status.
  The session that stops on a changed profile gives the profiles,
  and `oshbx plugins disable` removes the profiles of the plugin from the stamp of the last setup.
- `sessions`: a command that forgets a sandbox keeps its sync lock file.
  `halt` goes on past a lock it can't open.
- `portability`: what a sandbox needs to save what plugins keep, and the two ways out when one is missing.

## Impact

- Code: the entry point.
  It takes the load order, the trust at load, the usage, `help`, `discard --state` and `halt`.
  `lib/oshbx/plugin.sh`, for the conf, the drop-ins, the wants and the `plugins` command.
  `lib/oshbx/state.sh`, for archives, and the sandbox library, for probe, pack and unpack.
  `lib/oshbx/sync.sh`, for `discard --state`, `forget_state` and `run_hook`.
  `lib/oshbx/lifecycle.sh`, for the profile gate, the instructions file and the network drop-ins.
  `lib/oshbx/setup.sh`, for the credential status and the stamp after a `disable`.
  `lib/oshbx/diagnose.sh` and `lib/oshbx/compute_driver.sh`, for the mount configuration.
  The completion scripts, and the 13 plugins that convert or change.
- Tests: `plugin-api`, `plugin-trust`, `sandbox-volumes`, `sandbox-policy`, `sandbox-calls`, `sandbox-lifecycle`,
  `command-interface`, `configuration`, `bundled-plugins`, `bundled-harnesses`, `shell-completion`, `sessions`, `setup`,
  `diagnose` and `portability`.
  In CI, `integration/gateway/docker-mcp.bats`
  (the gateway's image, the deny entry, with no address pinned)
  and the instruction file in the images of the three harnesses.
- Docs: the README, `writing-a-plugin.md`, `configuration.md`, `commands.md`, `security.md`,
  and the page of each plugin that converts.
- A plugin of the user's own asks for its trust once,
  and a sandbox without `tar` and `gzip` can't save what plugins keep.
