# Tasks

The plugins follow `plugins/pass`: `plugin.sh` holds the hook, and a README says what the host needs.
The tests go in `tests/bundled-plugins.bats`, next to those of `pass`.

## 1. The mocks and the helpers of the tests

- [x] 1.1 In `tests/bin/security` and `tests/bin/secret-tool`, add a mock on the model of `tests/bin/pass` (decision 5).
      `security` logs `security $*` to `$MOCK_LOG`.
      `find-generic-password` prints `${MOCK_SECURITY_TOKEN-}` and exits with `${MOCK_SECURITY_RC:-0}`.
      `secret-tool` logs `secret-tool $*`.
      `lookup` prints `${MOCK_SECRET_TOOL_TOKEN-}` and exits with `${MOCK_SECRET_TOOL_RC:-0}`.
      Any other command exits with 2, as the mock of `pass` does.
      Verify that `hk check tests/bin/security` and `hk check tests/bin/secret-tool` pass.
- [x] 1.2 In `tests/bundled-plugins.bats`, add `credential_profile`,
      which takes the plugins to link and does what `pass_profile` does.
      That is the profile `two`, its credential `ZAI_CODING_PLAN_API_KEY` and `MOCK_PROFILES=import`.
      Make `pass_profile` call it with `pass`.
      Add `without_tool`, which takes a tool and gives `oshbx` a PATH without it (decision 5).
      A directory of PATH that has the tool stands in through links to its other entries.
      That keeps the rest of `/usr/bin` on macOS, where `security` sits next to the tools oshbx needs.
      Verify that `bats --print-output-on-failure tests/bundled-plugins.bats` passes.

## 2. The keychain-macos plugin

- [x] 2.1 In `plugins/keychain-macos/plugin.sh`, add `keychain_macos_secret` on the model of `pass_secret`
      (decisions 2 and 4).
      Where `command -v security` fails, return 1.
      Run `security find-generic-password -s openshell -a "$1" -w`.
      On 44, print
      `ERROR: missing keychain entry openshell/$1 (profile $PROFILE_ID); add it with: security add-generic-password -U -s openshell -a $1 -w`
      to stderr and return 2.
      On any other status, print `ERROR: the keychain can't show openshell/$1` to stderr and return 2.
      Verify that `hk check plugins/keychain-macos/plugin.sh` passes.
- [x] 2.2 In `tests/bundled-plugins.bats`,
      add a test for each scenario of the requirement "The credentials in the keychain" in the form of those of `pass`.
      The test "An entry for the keychain-macos plugin" links `keychain-macos` alone, with `MOCK_SECURITY_TOKEN=t0k3n`.
      The setup succeeds, the log has `security find-generic-password -s openshell -a ZAI_CODING_PLAN_API_KEY -w`,
      and the log holds `t0k3n` once, in the environment of the provider call.
      The test "The tool is missing" links `keychain-macos` and `pass`, with a pass entry and `without_tool security`.
      The setup succeeds with the value of `pass`, and the log has no call of `security`.
      The test "A missing entry" sets `MOCK_SECURITY_RC=44`.
      The status is 1, the output has the message with
      `security add-generic-password -U -s openshell -a ZAI_CODING_PLAN_API_KEY -w`, and the mock of OpenShell gets no
      `provider create`.
      The test "The keychain can't show it" sets `MOCK_SECURITY_RC=1`.
      The status is 1, and the output has `ERROR: the keychain can't show openshell/ZAI_CODING_PLAN_API_KEY`.
      Verify that `bats --print-output-on-failure tests/bundled-plugins.bats` passes.
- [x] 2.3 In `plugins/keychain-macos/README.md`, copy the README of `pass` with the tool of this plugin (decision 3).
      **Needs on the host:** macOS, and an entry of service `openshell` for each credential.
      Give `security find-generic-password -s openshell -a NAME -w` as the read,
      and `security add-generic-password -U -s openshell -a NAME -w` as the command that adds an entry.
      Say that `-w` last makes `security` ask for the password.
      Add a section "Set a credential" with the commands for `ZAI_CODING_PLAN_API_KEY` and for `ANTHROPIC_API_KEY`.
      The section gives the command that adds an entry and the read, with the credential's name in place of `NAME`.
      It gives `security delete-generic-password -s openshell -a NAME` too, which removes the entry.
      Say that the command that adds an entry makes `security` ask for the password twice.
      Say that running it again replaces the entry.
      Say to run the commands in a desktop session, which unlocks the login keychain.
      Say that the plugin returns 1 where `security` isn't on PATH, and oshbx asks the next plugin then.
      Say that a user links one plugin that gives credentials, because `pass` stops the setup on a credential it lacks.
      Verify that `hk check plugins/keychain-macos/README.md` passes.

## 3. The secret-service-linux plugin

- [x] 3.1 In `plugins/secret-service-linux/plugin.sh`, add `secret_service_linux_secret` on the model of `pass_secret`
      (decisions 2 and 4).
      Where `command -v secret-tool` fails,
      print `ERROR: secret-tool is not on PATH; install it: the package libsecret-tools on Debian and Ubuntu` to stderr
      and return 2.
      Run `secret-tool lookup service openshell username "$1"`.
      Where it fails, print
      `ERROR: missing Secret Service entry openshell/$1 (profile $PROFILE_ID), or no Secret Service answers on this host; add it with: secret-tool store --label="openshell $1" service openshell username $1`
      to stderr and return 2.
      Verify that `hk check plugins/secret-service-linux/plugin.sh` passes.
- [x] 3.2 In `tests/bundled-plugins.bats`,
      add a test for each scenario of the requirement "The credentials in the Secret Service" as in 2.2.
      The test "An entry for the secret-service-linux plugin" links `secret-service-linux` alone,
      with `MOCK_SECRET_TOOL_TOKEN=t0k3n`.
      The setup succeeds, and the log has `secret-tool lookup service openshell username ZAI_CODING_PLAN_API_KEY`.
      The test "The tool is missing" links `secret-service-linux` alone and calls `without_tool secret-tool`.
      The status is 1, and the output has the message with `libsecret-tools`.
      The test "No entry, or no Secret Service" sets `MOCK_SECRET_TOOL_RC=1`.
      The status is 1, and the output has
      `secret-tool store --label="openshell ZAI_CODING_PLAN_API_KEY" service openshell username ZAI_CODING_PLAN_API_KEY`.
      Verify that `bats --print-output-on-failure tests/bundled-plugins.bats` passes.
- [x] 3.3 In `plugins/secret-service-linux/README.md`, copy the README of `pass` with the tool of this plugin
      (decision 3).
      **Needs on the host:** a Linux host that runs a Secret Service in a desktop session.
      The host has `secret-tool` on PATH too, the package `libsecret-tools` on Debian and Ubuntu.
      It also has an entry of service `openshell` with username `NAME` for each credential.
      Give `secret-tool lookup service openshell username NAME` as the read.
      The command that adds an entry is `secret-tool store --label="openshell NAME" service openshell username NAME`.
      Say that `secret-tool store` reads the password from the terminal.
      Add a section "Set a credential" with the same commands for the two credentials, as in 2.3.
      It gives `secret-tool clear service openshell username NAME` too, which removes the entry.
      Say that `secret-tool store` asks for the password once.
      Say that running it again replaces the entry.
      Say to run the commands in a terminal of a desktop session, where a Secret Service answers.
      Say that one message covers an entry that's missing and a host without a Secret Service, as over SSH.
      `secret-tool lookup` exits with 1 in both cases.
      Say the same about linking one plugin as in 2.3.
      Verify that `hk check plugins/secret-service-linux/README.md` passes.

## 4. Documentation and the main spec

- [x] 4.1 In `README.md`, add a row for `keychain-macos` and a row
      for `secret-service-linux` to the table of the bundled plugins, after `pass`.
      In the sentence before the snippet, say to link one of the three plugins that give credentials.
      After the line of `pass insert` in the snippet,
      add the comment `# instead of pass: plugins/keychain-macos on macOS, or plugins/secret-service-linux on Linux`.
      In the section "Uninstall" of `README.md`, after the line on the keys in `pass`, add a line.
      It says that the entries of `openshell` in the keychain and in the Secret Service remain in place.
      Verify that `hk check README.md` passes.
- [x] 4.2 In `openspec/specs/bundled-plugins/spec.md`,
      make the Purpose end its list with
      `the credentials in pass, in the keychain of macOS and in the Secret Service of Linux`.
      A delta ignores the Purpose of a capability that exists, so this edit goes to the main spec by hand.
      Verify that `hk check openspec/specs/bundled-plugins/spec.md` passes.
- [x] 4.3 In `agents/claude/README.md`, change the sentence that says to add the key to `pass`.
      The sentence says that the key is `openshell/ANTHROPIC_API_KEY` in `pass`,
      or an entry of account `ANTHROPIC_API_KEY` in the keychain or in the Secret Service.
      It also says that the READMEs of the two plugins give the command that adds it.
      Keep `openshell/ANTHROPIC_API_KEY`, which a test of `tests/bundled-agents.bats` looks for.
      `README.md` has no sentence on the key: its snippet covers `pass`, and task 4.1 adds the other two plugins to it.
      Verify that `hk check agents/claude/README.md` passes.

## 5. Checks

- [x] 5.1 Verify that `bats --print-output-on-failure tests` passes and that `hk check --all` passes.

## Workflow follow-up

- On a Mac, add an entry with `security add-generic-password -U -s openshell -a NAME -w` and check that `-w` last asks
  for the password.
  Run `oshbx setup` with `plugins/keychain-macos` linked alone, with the entry and without it.
  Check the status of `security` for an entry that's missing, and the message of the plugin.
- On a Linux desktop, add an entry with `secret-tool store --label="openshell NAME" service openshell username NAME`
  and run the same setup with `plugins/secret-service-linux`.
  Over SSH, check that `secret-tool lookup` exits with 1 when no service answers.
- Check the name of the package of `secret-tool` on Debian and Ubuntu.
- Archive the change once the tasks are complete.
