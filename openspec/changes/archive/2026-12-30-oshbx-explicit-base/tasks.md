# Tasks

Each scenario of the delta gets a test named after it.
The new ones are in `tests/sandbox-image.bats`, under two requirements.

- `The base` gets `A directory of the default base`, the scenario of the base that `base=` names,
  and `A link whose target is gone`
- The new requirement gets `A file that is no drop-in` and `A directory that ends in .yaml`

The test `Bundled base fallback` of `configuration` (`tests/configuration.bats:932-951`) goes:
it pins the behaviour that changes, and its heading is in no requirement.
Its three parts are the first three scenarios.
The tests that change the copy of `alpine` in the configuration folder and expect it built get `base=alpine`.
`integration/` builds on the bundled base and doesn't change.

Tasks end with a test or a command.
The unit tests and the lint run in a checkout without Docker.

## 1. The base

- [x] 1.1 In `tests/sandbox-image.bats`, add three tests under `The base`.
      `A directory of the default base`: `ready proj` and a marker in `$OSHBX_CFG/bases/alpine/`, with no `base=` line.
      `oshbx "$d" rebuild` succeeds, and the mock log has no `docker build context: <marker>`.
      The scenario of the base that `base=` names: the same with `base=alpine` in `config`, and the log has the line.
      `A link whose target is gone`: `base=alpine`,
      and `bases/alpine` a link to a path
      that doesn't exist. oshbx stops with `bases/alpine is a link whose target is gone`.
      Remove the test `Bundled base fallback` of `configuration`.
      Run them first and watch them fail: `bats -f 'A directory of the default base' tests/sandbox-image.bats`.
- [x] 1.2 `lib/oshbx/lifecycle.sh`, `resolve_base` (design, decision 2).
      When `CFG_BASE` is set alone, oshbx reaches the link whose target is gone,
      the directory of the configuration folder and its stop.
      Else it takes the bundled base, then the stop that gives the bases.
      The tests that change the copy of `alpine` add `base=alpine` to `config`.
      In `tests/sandbox-image.bats`: `The inputs of an image (The label)`
      and `The base is built by its own hash (An unchanged base)`.
      `Superseded images are removed (The base changed)` follows.
      In `tests/sandbox-policy.bats`: both tests under the policy assembled at each start.
      `The static half alone in the base (Rules in the base)`
      and `Read-only mounts join the policy (A list that cannot be extended)` follow.
      In `tests/bundled-harnesses.bats`: `Both harnesses run on the base (Alpine)`.
      `The base (The default)` of `tests/sandbox-image.bats` drops its line on `alpine-marker`,
      which pinned the copy built without the line.
      Verify:
      `bats tests/sandbox-image.bats tests/sandbox-policy.bats tests/bundled-harnesses.bats tests/configuration.bats`.
- [x] 1.3 The docs say that `base=` selects a base of your own.
      `docs/src/install.md:132`: the image comes from the bundled `alpine`
      unless `base=` in `config` names a base of the configuration folder.
      The row of `base=` at `docs/src/configuration.md:24` and `skills/oshbx-config/SKILL.md:79` says
      that the line selects a base of your own.
      `docs/src/configuration.md:164-176`: one sentence under "A base of your own":
      oshbx builds on it when `base=` names it, and on the bundled `alpine` without the line.
      `docs/src/writing-a-plugin.md:564` and `skills/oshbx-config/SKILL.md:101`:
      the sentence on Trust says that a base of your own builds when `base=` names it.
      Verify: `hk check --all`.

## 2. The drop-ins of the base that are no drop-ins

- [x] 2.1 In `tests/sandbox-image.bats`, add two tests under the new requirement.
      `A file that is no drop-in`: `ready proj` and a `README.md` in `$OSHBX_CFG/bases/alpine.d`.
      `oshbx "$d" rebuild` stops oshbx before anything runs.
      Its `ERROR:` line names the file and says to rename it to end in `.yaml` or remove it.
      The mock log has no `docker build`.
      `A directory that ends in .yaml`: the same with `bases/alpine.d/x.yaml` a directory.
      The output has no `read error` and no `unbound variable`.
      Run them first and watch them fail: `bats -f 'A directory that ends in .yaml' tests/sandbox-image.bats`.
- [x] 2.2 `lib/oshbx/lifecycle.sh`: `base_dropins_check` (design, decisions 3 and 4), at the end of `resolve_base`.
      It goes through `dropins_of "$OSHBX_CFG/bases/$BASE.d" all`, skips `image` when it's a directory,
      and stops on the rest that isn't a regular `*.yaml` file:
      `the base ${BASE}: ${p} is no drop-in: a drop-in of the base is a regular file that ends in .yaml, or a directory image`
      with `Rename the file to end in .yaml, or remove it`.
      `diagnose` prints it after `FAIL sandbox policy`.
      Verify: the tests of 2.1, `bats tests/diagnose.bats tests/sandbox-policy.bats`.

## 3. Integration

- [x] 3.1 `hk check --all`, `make test` and `openspec validate oshbx-explicit-base --strict` pass.
- [x] 3.2 `integration/image/sandbox-image.bats` runs on a real Docker or Podman
      (`make test-image`): the chain builds on the bundled `alpine`.
      `integration/gateway/sandbox-policy.bats` still reads the drop-in of the base without a `base=` line.

## Workflow follow-up

- Release note, in the GitHub release:
  "A base in `~/.config/oshbx/bases/` is built only when `base=` names it since <version>.
  Add `base=<name>` to `config` to keep yours."
- Archive the change, then check that `openspec validate --specs --strict` passes.
- `oshbx-backlog.md` loses the first item of `plugin-trust` and the item of `sandbox-image`.
- The follow-up, if a configuration folder from elsewhere matters: a question and a record for a base,
  as `plugin-trust` has for a plugin.
