# Design

## Context

See proposal.md for why.
The code before this change:

- `CFG_BASE` (`oshbx:254`) holds the value of the `base=` line of `config`, empty without one,
  and `BASE="${CFG_BASE:-alpine}"` (`:566`).
- `resolve_base` (`lib/oshbx/lifecycle.sh:19-33`) stops on a link whose target is gone,
  then takes `$OSHBX_CFG/bases/$BASE` when it's a directory, else the bundled one, else stops.
  `chain_stages` (`:46`), `preflight` (`:515`) and `diagnose` (`lib/oshbx/diagnose.sh:110`) call it.
- `chain_stages` (`:44-54`) adds the layer of `bases/$BASE.d/image` after the base,
  and `network_fragments` (`:337-347`) yields `bases/$BASE.d/*.yaml` through `dropins_of`
  (`lib/oshbx/plugin.sh:166-181`), which lists whatever exists, a directory and a dangling link too.
- `plugin_dropins_check` (`plugin.sh:187-203`) is the model:
  it stops on an entry of `plugins/<name>.d/` that is neither a regular file of a known suffix
  nor the `image` directory. oshbx doesn't check `bases/<base>.d/`.
- `fragment_check` (`lifecycle.sh:397-410`) reads a fragment with `done <"$f"`.
  With `set -euo pipefail`, a directory named `x.yaml` fails there before any `die`: `read error: Is a directory`,
  then `line: unbound variable` in the `read` of the caller.
- Tests: `ready` (`tests/test_helper.bash:302-317`) copies the bundled `alpine` into the configuration folder through
  `use_bundled base alpine`, so most tests have a copy there and no `base=` line.
  The mock `docker` logs the stage (`docker build context: <marker>`),
  which is how a test tells the two directories apart (`tests/configuration.bats:950`).
- The test `Bundled base fallback` of `configuration` (`tests/configuration.bats:932-951`) pins the older behaviour,
  and its heading is in no spec.
  The `alpine-marker` line of `The base (The default)` in `tests/sandbox-image.bats` pins it too.

## Goals / Non-Goals

**Goals:**

- Without `base=`, the bundled base, as the spec says.
- The drop-in directory of the base refuses what a plugin's refuses, before anything runs.

**Non-Goals:**

- A question and a record for a base, as `plugin-trust` has for a plugin.
- Asking for `bases/<base>.d/`: it adds a layer and rules, and replaces nothing.
- A file under `bases/<base>.d/image` with a newline in its name, which `plugin_dropins_check` refuses for a plugin.

## Decisions

**1. The condition is `CFG_BASE`, not the directory.**
The alternatives were a question at `oshbx setup`, a command of its own, and a record as a plugin has.
`setup` has no `--yes`, and a question there hangs a scripted setup.
A command reaches `USAGE`, `COMMANDS`, the completions and `docs/src/commands.md` for one question.
With a record, every edit of a base the user wrote stops oshbx.
`CFG_BASE` is there already and says exactly "the user wrote the line."

**2. The condition guards the stops of the configuration folder.**
The link whose target is gone and the remedy "not in … or …" are reached with `base=` alone.
Without the line, oshbx doesn't look at the configuration folder for the base.
A `bases/alpine` that is such a link stops nobody: the user didn't name it.
`bases_there` still lists the bases of the folder in the remedy of a misspelt `base=`.

**3. `base_dropins_check` runs at the end of `resolve_base`.**
One check for the three callers: `chain_stages`, `preflight` and `diagnose`,
which prints the failure after `FAIL sandbox policy`.
It is a function of its own beside `bases_there`, about ten lines, and not `plugin_dropins_check` with a directory.
The kinds differ (`.yaml` and `image` alone), and the message gives the base.
It goes through `dropins_of … all`, which lists a dangling link too,
so a link named `x.yaml` stops as no drop-in instead of failing in `fragment_check`.

**4. Both cases stop: the directory named `*.yaml` and the other names.**
The backlog had a warning for a `README.md` or a `*.yml`.
A `10-tools.yml` is a rule someone wrote that isn't in the policy, and a warning scrolls by.
A plugin's `.d/` stops on it too.

**5. `bases/<base>.d/` is read with the line and without it.**
The spec makes it that of `alpine` when `config` has no `base=` line.
It extends the base that is built, whichever directory that came from.

**6. Tests first, per requirement.**
In `tests/sandbox-image.bats`, the scenarios of "The base" take the place of the three parts of the
`Bundled base fallback` test.
The marker of the copy is in the image with `base=alpine` and not without it.
The tests that change the copy of `alpine` and expect it built add `base=alpine` to `config`.

## Risks / Trade-offs

- [An install whose `bases/alpine/` replaced the bundled base without the line gets the bundled one.] → One line in
  `config`.
  `docs/src/install.md:132` said the opposite until now.
  The docs change with it. oshbx can't tell a copy that was meant from one that tooling left: no migration.
- [`diagnose` stops on a `README.md` in `bases/alpine.d/` that did no harm before.] → It gives the file and the fix,
  and a plugin's `.d/` has stopped on it since `oshbx-dropin-model`.
- [A configuration folder from elsewhere that comes with the `base=` line still gets its base.] → Accepted.
  The question and the record are the follow-up the proposal names.
- [Identical copies let a test pass by accident.] → The new scenarios put a marker in the copy
  and read the mock's `docker build context:` line.
  The existing tests that change the copy say `base=alpine`.

## Migration Plan

1. Land in one PR.
2. A user with a base of her own adds `base=<name>` to `config`.
3. Rollback: the previous version takes the base of the configuration folder without the line again,
   and ignores the files this change refuses.
