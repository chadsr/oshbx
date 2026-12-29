# Tasks

The place a plugin adds an ask rule to is a property of each harness, and `github` is the first plugin that uses it.
The tests of the place go in `tests/bundled-harnesses.bats`, and those of the plugin in `tests/bundled-plugins.bats`,
next to the ones of its profile.
Claude Code reads the directory itself, and its part is a file of the plugin in the right place.
`tests/bundled-harnesses.bats` runs the scripts of Codex and of OpenCode on a copy in a temp dir,
as it does for the fixed list.
`tests/image.sh` checks the three files in the final image.
Each scenario of a delta gets a test named after it.

Each task of groups 1 to 3 ends with a command that runs in a checkout without Docker and without a gateway.
`tests/image.sh` is written and linted there, and CI runs it in Test (sandbox images) on each pull request.
The run on a machine with a gateway is the check of the maintainer, in the follow-up.

## 1. The place in Codex and in OpenCode

- [x] 1.1 In `tests/bundled-harnesses.bats`,
      make `mcp_list` read `LIST_DIR` and `LIST_EXT` from the first line `for f in …; do` of the script.
      That line is the one of the servers.
      Add `ASK_DIR`, the directory of the line that ends in `/ask`, with nothing when a script has none.
      For Codex, `codex_list_files` gives the two files of its list under the temp dir of the test.
      Add the tests of `The ask rules in Codex` and of `The ask rules in OpenCode`.
      Run them on the copies of their scripts, each with a fragment of its own.
      For OpenCode, `A rule is a statement of policy` writes one file and reads that `policies` ends with the statement.
      For Codex, `A rule is a rule of the requirements` writes one file.
      It reads that `requirements.toml` ends with its tables, after the identities of the fixed list.
      `A file that isn't an array` writes `{}` for OpenCode
      and gets a failure with `ERROR: <dir>/<file> is not a JSON array`.
      `A file holds another table` writes a file with a `[features]` table for Codex.
      It gets a failure with `ERROR: <file> has a table other than [[rules.prefix_rules]]`.
      `The script runs again` compares each file with what the first run wrote.
      Add the tests of `The ask rules a plugin adds` that run on a script.
      With no file, the file of each list has the deny or the identities of the fixed list alone.
      The `Dockerfile` of each harness names neither its directory nor the file its script writes
      (`The place is empty`).
      With two files, both rules are in the file of the list (`Two plugins add a rule each`).
      With one file written twice, the file of the second alone is there (`A later plugin replaces a rule`).
      Verify that `bats --print-output-on-failure tests/bundled-harnesses.bats` fails on each new case of Codex
      and of OpenCode, and passes on the rest.
- [x] 1.2 In `plugins/opencode/image/mcp-list`, make `/etc/opencode/ask` as the script makes `/etc/opencode/mcp`.
      After the servers, read the `*.json` files of that directory in name order.
      A file that isn't a JSON array ends the build with `ERROR: <file> is not a JSON array`,
      as a server that isn't an object does.
      Write the statements of each file at the end of `policies`, and say so in the comment at the top of the script.
      The script keeps its name.
      Verify that the cases of OpenCode pass and that `hk check plugins/opencode/image` passes.
- [x] 1.3 In `plugins/codex/image/mcp-list`, make `/etc/codex/ask` as the script makes `/etc/codex/mcp`.
      After the identities, read the `*.toml` files of that directory in name order.
      A file with a table other than `[[rules.prefix_rules]]` ends the build with
      `ERROR: <file> has a table other than [[rules.prefix_rules]]`.
      That is because Codex reads `requirements.toml` without a check.
      Write the tables at the end of `requirements.toml`, under the marker `# The rules of plugins that ask`.
      Put them in the place of what an earlier run wrote, and teach `strip` to cut at that marker.
      Say so in the comment at the top of the script.
      The script keeps its name.
      Verify that the cases of Codex pass and that `hk check plugins/codex/image` passes.
- [x] 1.4 In `plugins/opencode/README.md`, add to `Extending and overriding` a paragraph.
      It starts `**A rule that asks goes through a plugin.**` and says that `/etc/opencode/ask/` has one file
      for each plugin, named after it.
      Each file has an array of statements of policy.
      The script of the fixed list writes them into `opencode.json`,
      where they ask each time and a project can't lift them.
      A plugin copies its file there and runs the line that runs every script of the fixed list.
      One that sorts later by name replaces a file of the same name.
      `github` adds its rules when it's on.
      Make `docs/src/plugins/opencode.md` say the same.
      Verify that `vale plugins/opencode docs/src/plugins/opencode.md` passes and that `mdbook build docs` passes.
- [x] 1.5 In `plugins/claude/README.md`, add a paragraph that says how a plugin adds a rule that asks in Claude Code.
      The plugin puts a file in `/etc/claude-code/managed-settings.d/` with the rule under `permissions.ask`.
      The rule asks in `bypassPermissions`, and an `allow` in the settings of the host or of a project doesn't lift it.
      Make `docs/src/plugins/claude.md` say the same.
      Verify that `vale plugins/claude docs/src/plugins/claude.md` passes and that `mdbook build docs` passes.
- [x] 1.6 In `plugins/codex/README.md`, add a paragraph that says how a plugin adds a rule that asks in Codex.
      `/etc/codex/ask/` has one file for each plugin, named after it, with tables `[[rules.prefix_rules]]` alone.
      The plugin copies its file there and runs the line that runs every script of the fixed list.
      The script of the fixed list writes the tables into `requirements.toml`.
      There the rule asks each time, and the configuration of the host or of a project can't lift it.
      A layer that replaces `requirements.toml` runs the script after that, as the README says for the list.
      Make `docs/src/plugins/codex.md` say the same.
      Verify that `vale plugins/codex docs/src/plugins/codex.md` passes and that `mdbook build docs` passes.
- [x] 1.7 In `tests/bundled-harnesses.bats`,
      add the test of `The README of a harness says how a plugin adds an ask rule`.
      The README of each harness says how a plugin adds a rule that asks, and gives its place.
      For OpenCode that is `/etc/opencode/ask/`,
      for Claude Code `permissions.ask` in `/etc/claude-code/managed-settings.d/`, and for Codex `/etc/codex/ask/`.
      Verify that `bats --print-output-on-failure tests/bundled-harnesses.bats` passes.

## 2. The `github` plugin

- [x] 2.1 In `tests/bundled-plugins.bats`, add one list of the commands that ask,
      and derive from it what each file of the plugin contains.
      `A write asks` checks that the file of Claude Code lists each command as `Bash(<command> *)`,
      and `git push` without arguments too.
      It checks that the file of Codex covers each command with a rule of `prompt-user`.
      It also checks that the file of OpenCode has a statement of `experimental.tool.auto` and `deny`
      for `shell:<command> *`.
      `A read asks nothing` checks that each file contains the rules of the list and nothing else.
      `The plugin is off` checks that no `Dockerfile` under `plugins/`
      but the one of `github` copies into the three directories.
      `Only the plugin holds the rules` checks that the bundled configuration of each harness has no rule for `gh`
      or `git push`.
      It also checks that `plugins/github/image` has the three files.
      `The README says what asks` checks that the README gives `git push` and says that a command
      that reads doesn't ask.
      `The rules reach each harness` checks that the `Dockerfile` copies the three files to the directories of design 3,
      then runs `for s in /usr/local/lib/oshbx/mcp-list-*`.
      `Nothing else` lists the three files under `image/`.
      Verify that `bats --print-output-on-failure tests/bundled-plugins.bats` fails on each new case.
- [x] 2.2 In `plugins/github/image/`, add the three files of design 3, each with the commands of design 2.
      They are `github.claude.json`, `github.codex.toml` and `github.opencode.json`.
      In `Dockerfile`, copy them to `/etc/claude-code/managed-settings.d/github.json`,
      `/etc/codex/ask/github.toml` and `/etc/opencode/ask/github.json`.
      Then run the line that runs every script of the fixed list, as the `Dockerfile` of `docker-mcp` does.
      The layer has no other change.
      Verify that the cases of 2.1 pass and that `hk check plugins/github/image` passes.
- [x] 2.3 In `plugins/github/README.md`, add the rules to what the plugin declares and a section `The ask rules`.
      It says which commands ask, and that a command that reads doesn't ask.
      It also says that a refusal sends nothing to GitHub, and that each harness asks in its own way.
      Add the same section to `docs/src/plugins/github.md`, after `The profile`, with why the rules ask.
      A write on GitHub is done before the user reads the diff that the pull brings back.
      Say that a command with its flags ahead of the verb, or a script that wraps `gh`, isn't caught.
      Say that the token is the limit, so it stays fine-grained.
      In `docs/src/plugins.md`, end the row of `github` with `and a rule that asks before a write on GitHub`.
      Verify that `vale plugins/github docs/src/plugins/github.md docs/src/plugins.md` passes,
      that `mdbook build docs` passes and that the cases of the README pass.
- [x] 2.4 In `docs/src/writing-a-plugin.md`,
      add to `A layer` a paragraph that says where a plugin adds a rule that asks before a command.
      It gives the three directories of design 3 and a link to the page of each harness.
      Verify that `vale docs/src/writing-a-plugin.md` passes and that `mdbook build docs` passes.

## 3. The pins

- [x] 3.1 In `plugins/opencode/image/Dockerfile`,
      move the image to `ghcr.io/anomalyco/opencode:2.6.4` followed by the digest of that tag,
      which `docker buildx imagetools inspect ghcr.io/anomalyco/opencode:2.6.4` prints.
      The sandbox where this change was planned can't reach `ghcr.io`, so a machine that can gives the digest.
      Verify that the line has `2.6.4@sha256:` and that `hk check plugins/opencode/image` passes.
      CI builds the layer in Test (sandbox images), where `opencode --version` runs.
- [x] 3.2 In `plugins/claude/image/package.json`, set the four packages `@anthropic-ai/claude-code-*` to `2.1.353`,
      and regenerate `package-lock.json` with `npm install --package-lock-only --ignore-scripts`.
      Verify that each of the two files matches `2.1.353` and doesn't match `2.1.347`,
      and that `hk check plugins/claude/image` passes.
      CI builds the layer in Test (sandbox images), where `claude --version` runs.

## 4. The image

- [x] 4.1 In `tests/image.sh`, add `/etc/codex/ask` and `/etc/opencode/ask` to what must be there and belong to root.
      In the chain with every plugin, compare `/etc/claude-code/managed-settings.d/github.json`,
      `/etc/codex/ask/github.toml` and `/etc/opencode/ask/github.json` with the files of the plugin, byte for byte.
      Check that `requirements.toml` ends with the tables of `github.codex.toml`,
      and that the `policies` of `/etc/opencode/opencode.json` end with the statements of `github.opencode.json`.
      In the chain of the harnesses alone, check that none of the three files is there.
      Verify that `hk check tests/image.sh` passes.
      CI runs it in Test (sandbox images).

## 5. The whole

- [x] 5.1 Run `hk check --all`, `bats --print-output-on-failure tests`
      and `openspec validate oshbx-github-ask-rules --strict`.
      Verify that each passes.
- [x] 5.2 In `openspec/specs/bundled-harnesses/spec.md` and `openspec/specs/bundled-plugins/spec.md`,
      extend each Purpose by hand.
      The first says where a plugin adds a rule that asks,
      and the second gives the rule of `github` that asks before a write on GitHub.
      A delta ignores the Purpose of a capability that exists.
      Verify that `hk check openspec/specs` passes.

## 6. The form of a rule of Codex

A rule of `requirements.toml` has a `pattern` of tokens,
and Codex 0.179.0 rejects the bare strings that `github.codex.toml` has.
It then stops at its start, and no test reads the file with Codex.

- [x] 6.1 In `plugins/github/image/github.codex.toml`, write the `pattern` of each rule as tokens,
      one `{ token = "<word>" }` by word.
      In `tests/bundled-harnesses.bats`, make `ask_fragment` write a rule in that form and `asked_rules` read it.
      In `tests/bundled-plugins.bats`, make `codex_asks` read it.
      Verify that `bats --print-output-on-failure tests/bundled-plugins.bats` fails on `A write asks`
      before the file changes, and that
      `bats --print-output-on-failure tests/bundled-harnesses.bats tests/bundled-plugins.bats` passes after it.
- [x] 6.2 In `plugins/github/image/Dockerfile`, after the line that runs every script of the fixed list.
      Read the configuration back when Codex is in the image.
      Use `HOME`, `TMPDIR` and `CODEX_HOME` on a tmpfs, as the `Dockerfile` of `codex` does.
      The line is `codex app-server --print-startup-config --strict-config`.
      In `tests/bundled-plugins.bats`, make `The rules reach each harness` check that the `Dockerfile` reads it back.
      In `plugins/codex/image/Dockerfile`, correct the comment that says `requirements.toml` has no such check.
      Verify that bats fails on `The rules reach each harness` before the line is there,
      and that `hk check plugins/github/image plugins/codex/image tests/bundled-plugins.bats` passes.
- [x] 6.3 In `plugins/codex/README.md`, say that each table has a `pattern` of tokens,
      with `pattern = [{ token = "gh" }, { token = "pr" }]` as the example,
      and make `docs/src/plugins/codex.md` say the same.
      Verify that `vale plugins/codex docs/src/plugins/codex.md` passes, that `mdbook build docs` passes,
      and that the cases of the README pass.
- [x] 6.4 Run `hk check --all`, `bats --print-output-on-failure tests`
      and `openspec validate oshbx-github-ask-rules --strict`.
      Verify that each passes.

## 7. One list in each harness

Group 2 lists fifteen commands, and a command of `gh` that it doesn't name asks nowhere.
The list grows to the 31 of design 2.
It's the same in each harness, and a read of `gh` never asks.
A blanket on `gh` would ask before a read in Claude Code and in Codex, which stops a session that only reads.

- [x] 7.1 In `tests/bundled-plugins.bats`, make `GITHUB_ASKS` the list of design 2 and drop the list of the reads.
      `A write asks` checks that the file of Claude Code lists `Bash(<command>)` and `Bash(<command> *)`.
      It checks that the file of Codex has a rule of `prompt-user`,
      and that the file of OpenCode has a statement of `deny`.
      That is for each command of the list.
      `A read asks nothing` takes `gh pr view` and `gh pr list` and checks that each file has a rule for neither.
      `The README says which commands ask` checks that the README says it for each command of the list,
      and that the page says the same.
      Verify that `bats --print-output-on-failure tests/bundled-plugins.bats` fails on each case that changed.
- [x] 7.2 In `plugins/github/image/`, write the three files from the list, with a rule for each command alone.
      Verify that the cases of 7.1 pass and that `hk check plugins/github/image` passes.
- [x] 7.3 In `tests/bundled-harnesses.bats`, drop the case of `A statement allows what an earlier one asks`.
      Verify that `bats --print-output-on-failure tests/bundled-harnesses.bats` passes.
- [x] 7.4 In `plugins/github/README.md`, write `The ask rules` again with the list by command.
      It says that a read of `gh` never asks.
      It says that a write the list doesn't name runs without a question, and that in Codex `git push 2>&1` doesn't ask.
      Make `docs/src/plugins/github.md` say the same.
      In `plugins/opencode/README.md` and `docs/src/plugins/opencode.md`, drop the sentences on a statement of `allow`.
      In the `Declares` bullets of the README and the page, say again that the rule asks before a write on GitHub.
      Do so in the row of `github` in `docs/src/plugins.md`
      and in the Purpose of `openspec/specs/bundled-plugins/spec.md` too.
      In `plugins/codex/README.md` and `docs/src/plugins/codex.md`,
      correct the sentence that says the build reads `requirements.toml` without that check.
      Verify that vale passes on each file, that `mdbook build docs` passes,
      that `hk check openspec/specs` passes and that the cases of the READMEs pass.
- [x] 7.5 Run `hk check --all`, `bats --print-output-on-failure tests`
      and `openspec validate oshbx-github-ask-rules --strict`.
      Verify that each passes.

## Workflow follow-up

- On a gateway with `github` and a harness on, run a session.
  Have the agent run `git push`, `gh pr create`, `gh repo fork` and `gh secret set`.
  The harness asks, and a refusal sends nothing to GitHub.
  Have it run `gh pr view` and `gh pr list`, which run without a question.
  Do it for each of the three harnesses.
  Use the pins of this change: OpenCode 2.6.4, Claude Code 2.1.353 and Codex 0.179.0.
- In a session of Codex, have the agent run `git push 2>&1`.
  Codex asks nothing; where it asks, drop the sentence of the README that says it doesn't.
- In a session of Codex, have the agent write `.codex/rules/allow.rules` in the checkout,
  with a rule of `allow` for `git push`, then run `git push` again.
  Codex asks again, and the file comes back through the merge.
- In a session of Codex, have the agent run `rm -rf` on a directory of the checkout.
  Where Codex asks nothing, make `What it still asks` of `plugins/codex/README.md`
  and of `docs/src/plugins/codex.md` say that a rule of a plugin is what asks.
- Turn the plugin off, run `oshbx setup` and a session.
  The sandbox is replaced, and no file of the plugin is in the three directories.
- Archive the change once the tasks are complete.
- Once, put a bare string back in the `pattern` of a rule of `github.codex.toml` and build the chain with `codex`
  and `github` on.
  The build of the layer of `github` stops with `failed to parse requirements layer /etc/codex/requirements.toml`.
