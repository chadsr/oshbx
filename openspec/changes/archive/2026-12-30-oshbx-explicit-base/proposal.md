# Proposal

## Why

A base in the `bases/` of the configuration folder replaces the bundled one without a word.
`resolve_base` (`lib/oshbx/lifecycle.sh:19-33`) takes `bases/<base>` of the configuration folder whenever the directory
is there, and the base is `alpine` when `config` has no `base=` line.
A `bases/alpine/` in the configuration folder swaps the Dockerfile and the `policy.yaml`,
the static half of the sandbox policy, with no `base=` line and no question.
The requirement "The base" of `sandbox-image` already has oshbx build on the bundled `alpine`
when `config` has no `base=` line.
The test `Bundled base fallback` of `configuration` pins the older behaviour,
and its heading is in none of the requirements.
The `alpine-marker` line of `The base (The default)` under `sandbox-image` asserts that the copy is built.
The base brings a `RUN` as root at build time, and the stage follows links.
A link in the directory puts any host file into the image.

The change `oshbx-dropin-model` left the question of a base open: there is no command where a base could be asked.
The smaller fix is chosen here: no question and no record.
A base of the configuration folder is built when `base=` names it, and the line is the act.

The drop-in directory of the base, `bases/<base>.d/`, doesn't check its files either.
A directory named `x.yaml` makes `oshbx rebuild` exit 1 with no `ERROR` line
(`read error: Is a directory`, then `line: unbound variable`).
A `README.md` or `10-tools.yml` is ignored without a word: a rule someone wrote isn't in the policy.
`plugin_dropins_check` (`lib/oshbx/plugin.sh:187-203`) refuses both for `plugins/<name>.d/`.
`oshbx-policy-fragments` lints each fragment alone and didn't take this.

## What Changes

- **BREAKING: a base of the configuration folder is built only when `base=` names it.**
  Without a `base=` line, oshbx builds on the bundled `alpine`, whatever `bases/` holds.
  With `base=alpine`, it builds on the `alpine` of the configuration folder when that is there.
  The drop-in directory `bases/alpine.d/` is read as before, with the line and without it.
  No question and no record.
- **The drop-in directory of the base refuses what a plugin's refuses.**
  Anything in `bases/<base>.d/` that is neither a `*.yaml` file nor the `image/` directory stops oshbx
  before anything runs, with an `ERROR` line that gives the file and the fix.
- **Docs.**
  The page of install and the table of the configuration say that a base of your own replaces the bundled one.
  They say that `base=` selects it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sandbox-image`: "The base" gets a sentence,
  that a base of the configuration folder is built only when `base=` names it, and three scenarios:
  - a directory of the default base is not built.
  - a base named by `base=` is built.
  - a link whose target is gone stops oshbx when `base=` names it.
    A requirement is added.
    "The drop-ins of the base that are no drop-ins" stops oshbx on an entry that is neither a `*.yaml` file
    nor `image/`.
    Its two scenarios are a file that is no drop-in and a directory that ends in `.yaml`.

## Impact

- Code: `resolve_base` in `lib/oshbx/lifecycle.sh`, one condition on `CFG_BASE`, and `base_dropins_check` next to it,
  about ten lines.
- Tests: `tests/sandbox-image.bats` gets five tests named after the scenarios.
  The test `configuration: Bundled base fallback` goes: its three parts are the new scenarios under `sandbox-image`.
  `The base (The default)` loses its line on `alpine-marker`.
  The tests that change the copy of `alpine` in the configuration folder and expect it built get `base=alpine`:
  `tests/sandbox-image.bats`, `tests/sandbox-policy.bats`, `tests/bundled-harnesses.bats`.
- Docs: `docs/src/install.md:132`, `docs/src/configuration.md:24` and `:164-176`, `docs/src/writing-a-plugin.md:564`,
  `skills/oshbx-config/SKILL.md:79` and `:101`.
- Compatibility: an install whose `bases/alpine/` replaced the bundled base without a `base=` line gets the bundled one.
  The fix is one line in `config`.
- Not in this change: a question and a record for a base, as `plugin-trust` has for a plugin.
  `bases/<base>.d/` still builds without a question: it adds a layer and rules and replaces nothing.
  A configuration folder from elsewhere that comes with the `base=` line still gets its base.
- `oshbx-backlog.md` loses the first item of `plugin-trust` and the item of `sandbox-image`.
