# Tasks

Each scenario of the delta gets a test named after it.
The new ones are in `tests/sandbox-policy.bats`: `An indented fragment`,
`A line that is no key` and `A fragment that fails alone`.
`tests/diagnose.bats` gets `The policy passes` and `An indented fragment`, under `The sandbox policy`.
The other tests change because the form of a fragment changes.
The mock in `tests/bin/openshell` fails every lint when `MOCK_POLICY_LINT_FAIL` is set.
The test of the assembled policy leaves every fragment out.

Tasks end with a test or a command.
The unit tests and the lint run in a checkout without Docker.

## 1. The form of a fragment

- [x] 1.1 In `tests/sandbox-policy.bats`, write every fragment at column 0.
      The helpers change: `fragment()` (`:6-10`), `rule()` (`:228-230`)
      and the heredoc of the docker-mcp drop-in (`:290-309`).
      The fragments a test writes by hand change too (`:87`, `:101-102`, `:206`, `:215`).
      In `tests/plugin-api.bats`, three fixtures follow: `layer_plugin()` (`:35-36`), the fragment of `bare-network`
      (`:68`) and the drop-in of `:965-971`.
      In `tests/configuration.bats`: `:1184`.
      Every expected assembled policy is the fragments through `sed 's/^./  &/'` (`:38-43`, `:57-61`).
      The assertions on a fragment file follow: `:67` (`'^[A-Za-z0-9_-]+:'`),
      `:69` (`'^mise_[A-Za-z0-9_]+:$'`) and `:111` (`sed_i 's/^tools_download:/zzz_tools_download:/'`).
      In `tests/bundled-plugins.bats`: the mirror fixture (`:211`), `:325, :389, :494`
      (`grep -c '^[a-z0-9_-]*:'`),
      `:327, :391, :496` (`grep -c '^uv_'` and the two like it) and `:328, :392, :497` (`'^    - path: ...$'`).
      In `tests/bundled-harnesses.bats`: `:505` (`'^    - path: ...$'`).
      Add two tests under `Form of a network fragment`.
      `An indented fragment` writes a `network.yaml` two spaces in.
      The output gives `<file>:1:` and `Take the two leading spaces off each line`. oshbx doesn't create a sandbox.
      `A line that is no key` writes a drop-in whose third line is `- path: /bin`: the output gives `<drop-in>:3:`.
      Run them first and watch them fail: `bats -f 'Form of a network fragment' tests/sandbox-policy.bats`.
- [x] 1.2 `lib/oshbx/lifecycle.sh`, `assemble_policy`.
      `fragment_check` (design, decision 1) runs after the grep for middlewares, which stays.
      The regex of the duplicate scan becomes `^([a-z0-9_-]+):`.
      The `cat` of each fragment in the assembly becomes `sed 's/^./  &/' "$f"`.
      The `die` of the assembled lint loses `${SANDBOX_NAME}`, which `diagnose` doesn't have:
      `the assembled policy does not pass 'openshell policy lint'`.
      `fragment_check` gives `${f}:${n}: indented: ${line}` and `Take the two leading spaces off each line`,
      or `${f}:${n}: a line at column 0 that is no entry key: ${line}`
      and `Each entry starts at column 0, as mine_api:`.
      Verify: `bats tests/sandbox-policy.bats tests/plugin-api.bats`.
- [x] 1.3 The seven `plugins/*/network.yaml` lose two leading spaces on each line:
      `sed -i 's/^  //' plugins/*/network.yaml`.
      Then yamlfmt formats them, and the assertions of 1.1 follow what it writes.
      `hk.pkl`, in the same step: the wrapper of `openshell-policy` indents too
      (`cat "$f"` becomes `sed 's/^./  &/' "$f"`), and `yamlfmt` is `Builtins.yamlfmt` with no exclude.
      Verify: `bats tests/bundled-plugins.bats tests/bundled-harnesses.bats`, then `hk check --all`.
- [x] 1.4 The docs of the form change.
      `docs/src/writing-a-plugin.md:444-469`: the sentence at `:445`, the example block, and a rule in the list
      (each entry key at column 0, which oshbx indents).
      Then `docs/src/plugins/docker-mcp.md:109-110`,
      `plugins/docker-mcp/README.md:98-99` and `skills/oshbx-plugin/SKILL.md:145-151`, each with its block.
      `skills/oshbx-config/SKILL.md` gets a row in the table `When something fails`,
      for the stop of an indented fragment, with the remedy.
      Verify: `hk check --all`.

## 2. Each fragment alone

- [x] 2.1 In `tests/sandbox-policy.bats`, `linted_policy_is_created` (`:11-16`) takes the last lint of the mock log.
      The drop-in of docker-mcp expects 2 lints (`:312-314`): the one of the drop-in and the one of the assembly.
      `The assembled policy is not valid` (`:182-200`) leaves every fragment out,
      and keeps its assertions and its check of the order.
      Add a test for `A fragment that fails alone` under `Linted before creation`.
      A drop-in of `mine` has `hosts:`, and `MOCK_POLICY_LINT_FAIL` is set.
      The output gives the message of the mock and `<drop-in> does not pass 'openshell policy lint'`.
      The mock log counts one lint, and oshbx doesn't create a sandbox.
      Run it first and watch it fail: `bats -f 'Linted before creation' tests/sandbox-policy.bats`.
- [x] 2.2 `assemble_policy`, after the duplicate scan of a fragment: the wrapper `$WORK/fragment.yaml` and its lint
      (design, decision 2).
      `docs/src/writing-a-plugin.md:471` and `skills/oshbx-plugin/SKILL.md:154` say that oshbx lints each fragment alone
      and gives the one that fails.
      Verify: the tests of 2.1, `bats tests/diagnose.bats`, and `hk check --all`.

## 3. `diagnose`

- [x] 3.1 In `tests/diagnose.bats`, `Every link is checked (All in place)` (`:21-40`) expects `ok    sandbox policy`
      and 11 lines.
      Add a test for `The policy passes` under `The sandbox policy`: the line says ok, and the exit status is 0.
      Add one for `An indented fragment`: a drop-in of `mine` written two spaces in.
      The line after `FAIL  sandbox policy` gives `<drop-in>:1:`.
      `ok    docker` is still there, and the last line is the closing line.
      Run them first and watch them fail: `bats -f 'The sandbox policy' tests/diagnose.bats`.
- [x] 3.2 `lib/oshbx/diagnose.sh` gets the block of design, decision 3, before `run_hook diagnose` (`:108`).
      `skills/oshbx-config/SKILL.md:133-134`: `diagnose` checks the sandbox policy too.
      Verify: `bats tests/diagnose.bats`.

## 4. Integration

- [x] 4.1 `bats tests/sandbox-image.bats` passes untouched: it compares the harness fragments of MCP,
      which are JSON and TOML.
- [x] 4.2 `hk check --all`, `make test` and `openspec validate oshbx-policy-fragments --strict` pass.
- [x] 4.3 `integration/gateway/sandbox-policy.bats` runs on the gateway of `make test-integration`,
      with the CLI of v0.1.15 on PATH.
      It writes a drop-in of the base and one of a plugin: `oshbx diagnose` prints `ok    sandbox policy`,
      and a session starts.
      Run it: `PATH=/usr/sbin:$PATH bats integration/gateway/sandbox-policy.bats`.

## Workflow follow-up

- Release note, in the GitHub release:
  "Fragments are written at column 0 since <version>. oshbx stops on an indented fragment and names it:
  take the two leading spaces off each line."
- Archive the change, then check that `openspec validate --specs --strict` passes.
- One issue in `ai-openshell/openshell`: a merge of policy files offline,
  or `--format json` on `policy lint`. oshbx doesn't wait for it.
