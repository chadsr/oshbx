# Design

## Context

See proposal.md for why.
The code before this change:

- A drop-in directory is read through one lister, `plugin_dropins NAME KIND` (`lib/oshbx/plugin.sh:147`),
  with `KIND` one of `conf`, `sh`, `yaml` or `all`.
  `plugin_dropins_check` (`:162`) refuses everything that is not a regular file with one of the three suffixes.
  The spec turns that refusal into a scenario ("A directory in it"), so the check and the scenario change together.
- Trust is keyed on a plugin name: `trust_state`, `trust_hashes`, `trust_record`,
  `trust_diff` read `$STATE_DIR/trust/NAME`,
  and `trust_check` (`:748`) skips a bundled plugin before it looks at anything.
  `trust_hashes` lists the files through `plugin_files` (`:606`), which already gives each drop-in as `.d/FILE`.
  A directory among them would be hashed as unreadable.
- The chain is two parallel arrays, `CHAIN`
  (stage names) and `CHAIN_DIRS` (contexts), filled by `chain_stages` (`lib/oshbx/lifecycle.sh:35`).
  Staging (`cp_follow`), `stage_hash` and `chain_inputs` work on the directories alone.
  A new entry then costs one line in each array.
- `profile_files` and `profile_plugin` (`lib/oshbx/setup.sh:76-94`), `provider_remove`
  and `disable_plugins` (`plugin.sh:973-1014`) each build the path `${OSHBX_DIR[$name]}/profile.yaml` on their own.
- A credential comes from `credential()` (`setup.sh:163`): `pick credential`, then the hook.
  The confinement of `copy` lives in `conf_copy_src` (`plugin.sh:473`).
- Tests build their configuration folder through `config_plugins` in `tests/test_helper.bash`,
  which trusts every plugin of the folder.
  Several put drop-ins on bundled plugins.

## Goals / Non-Goals

**Goals:**

- One rule for every drop-in directory: it builds right after the unit it is named after.
  It is asked for once and hashed as a plugin is.
- No new file type: a layer is an `image/` directory with a `Dockerfile` at any location.
  The chain, the policy and the trust record already take that directory.
- Each piece lands alone: the record first, since the other pieces put programs into `.d`.

**Non-Goals:**

- Asking for a base of your own or for `bases/<base>.d`: there is no command where a base could be asked
  (proposal, "Not in this change").
  The record machinery of this change is what that follow-up will reuse.
- Keys of the conf on the base, a profile merged with the plugin's, and Dockerfile fragments in name order.

## Decisions

**1. The drop-ins of a bundled plugin are their own record, `<state>/trust/NAME.d`, asked at `plugins enable NAME`.**
The alternatives were adding them to the plugin's record and a new command.
A bundled plugin has none, and giving it one would make every oshbx update stop on a changed bundled file.
Such a command reaches `USAGE`, `COMMANDS`, the completions and `docs/src/commands.md`, for one question.
`plugins enable` already turns a plugin on and records it.
Its refusal path (`stays on as it was`, next command stops, `plugins disable` to turn it off) fits a drop-in directory
without a new rule.
The hashes cover the drop-ins alone, with the files of `.d/image` expanded,
so `trust_diff` gives a changed file as it does for a plugin.
A plugin name cannot hold a dot (`plugin.sh:954`), so `NAME.d` cannot collide with a plugin's record.

**2. The lister gets the new kinds, and the old kinds leave them out.**
`plugin_dropins` gains the kind `pluginsh` for `*.plugin.sh`.
The kinds `sh` and `yaml` no longer match `*.plugin.sh` and `profile.yaml`.
Today a suffix match on `.sh` sends host code into the sandbox as a POSIX fragment,
and `profile.yaml` is concatenated into the policy as a network fragment.
`plugin_dropins_check` accepts `image` as the one directory and `*.plugin.sh` as a suffix.
`plugin_files` expands `.d/image` with `find -L`, as it does for a plugin's layer.

**3. A host drop-in is sourced where `plugin.sh` is, right after it, and checked with `bash -n` first.**
`run_hook_one` (`plugin.sh:1185`) looks a hook up by `${name//-/_}_$hook`.
A drop-in that defines `docker_mcp_session_pre` doesn't need a dispatch of its own.
It replaces the plugin's hook by defining it again, which is the rule the sandbox drop-ins already follow.
The check runs where the file is sourced, not at `plugins enable`.
`wants` reads with grep and never sources, and `enable` doesn't load `plugin.sh`
(`plugin-api`, "The plugin file holds hooks alone").

**4. An entry in the chain for each new layer, right after the unit it extends.**
`chain_stages` appends `base.d/<base>` after the base when `bases/<base>.d/image/Dockerfile` exists,
and `layer/<name>.d` after `layer/<name>` when `plugins/<name>.d/image/Dockerfile` exists.
Both contexts go into `CHAIN_DIRS`, so staging, hashing and the inputs of the image are unchanged.
`bases_there` (`lifecycle.sh:48`) skips `*.d`,
and `dropin_orphans_warn` covers `bases/*.d` with the same sentence so a misspelt `<base>.d` is not silently ignored.
`network_fragments` yields `bases/<base>.d/*.yaml` first.
The duplicate-key check of `assemble_policy` (`:379-385`) then treats a base entry like any other.

**5. One helper for the profile of a plugin.**
`plugin_profile_file NAME` prints `plugins/NAME.d/profile.yaml` when it is there and the plugin's own otherwise.
`profile_files`, `profile_plugin`, `provider_remove`, `disable_plugins` and `plugin_wants` call it.
A replacement rather than a merge, because oshbx cuts no YAML (`sandbox-policy`, "A drop-in adds and never replaces").
The trade is that a replaced profile stops following the bundled one,
which the docker-mcp page already says of a copy of the plugin.

**6. `credential VAR PATH` is stored like `copy` and read before the hook.**
`conf_key` keeps the lines in `OSHBX_CREDENTIAL` (plugin, variable, path).
The path goes through `conf_path`, then `conf_home_src`, the check of the source of a `copy` with the key `credential`.
That check follows links and accepts a regular file below `$HOME` alone.
It refuses the same places `conf_copy_src` refused
(`~/.ssh`, `~/.gnupg`, `~/.aws`, `~/.password-store`, the configuration folders, the state folder).
`credential()` looks the variable up there, in load order, before `pick credential`,
which stops when no credential plugin is on.
That is what lets a setup with no credential plugin give a value.
The file is read whole with `mapfile`, and more than one line stops the setup.
The list rather than a function or a plugin: it is data.
The wants show it as a line, and the record hashes it as part of the conf.

**7. Tests first, per group.**
`AGENTS.md`: the requirement and scenario are in the deltas.
Each group's first task writes the tests named after them and watches them fail.

## Risks / Trade-offs

- [After the upgrade, every install with drop-ins on a bundled plugin stops once.] → The stop gives one command,
  `oshbx plugins enable NAME`.
  The stop prints the lines it will trust, and `--yes` exists.
  The docs page on trust says so.
  A user whose drop-ins were written by someone else sees them for the first time here.
- [A `profile.yaml` that was read as a network fragment is now a profile] → unknown names to `openshell policy lint`,
  which stops `setup` loudly and gives the file.
  No such file is known.
- [`bases/<base>.d` builds without a question] → the docs say it under Trust, in one line,
  next to the same statement about a base of your own.
  The follow-up in the proposal closes both.
- [The question for a bundled plugin with drop-ins that is already on reads oddly
  (`Trust the drop-ins of …`, then `enabled`)]
  → `enable_plugins` says `docker-mcp is on already, its drop-ins are trusted` in that case.
  Wording alone.
- [`bash -n` on `*.plugin.sh` runs for every command but the six that skip `plugin.sh`] → one bash per file,
  as for `*.sh` drop-ins with `sh -n` today.

## Migration Plan

1. Land the groups in order.
   Each is green on its own.
2. After the upgrade, a user with drop-ins on a bundled plugin runs `oshbx plugins enable NAME`
   once per plugin. per plugin, and that is all.
3. Rollback: the previous version ignores the records under `<state>/trust/*.d`.
   It stops on an `image/` directory with `is no drop-in` and on a `profile.yaml` at `openshell policy lint`,
   and it reads a `*.plugin.sh` as a sandbox fragment.
   A rollback then moves the new files out first.
