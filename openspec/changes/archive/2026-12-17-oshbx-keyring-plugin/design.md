# Design

## Context

See proposal.md for the reason of two plugins that read a keyring.
The change builds on:

- **`secret()` in `lib/oshbx/setup.sh` asks every agent and plugin that has a `secret` hook, in name order.** -
  **`secret()` in `lib/oshbx/setup.sh` asks every agent and plugin that has a `secret` hook, in name order.**
  A hook returns 0 with the value.
  With status 1 it leaves the credential to the next plugin.
  Status 2 stops the setup, after the hook printed why the credential is missing.
  Any other status stops the setup too.
- **`capture_hook` in `lib/oshbx/plugin.sh` runs a hook in a subshell**, with `set -e` off, and gives it `PROFILE_ID`,
  the id of the profile asked about.
- **`plugins/pass` is the model.**
  Its `plugin.sh` declares `pass_secret` and has no other function.
  A missing entry prints the command that adds it and returns 2.
  The plugin declares nothing.
  The value goes to OpenShell, which keeps it out of the sandbox.
- **A branch on the name of the OS is out**, by the rule of `portability`.
  The codebase doesn't run `uname`.
- **This checkout has neither `security` nor `secret-tool`.**

## Goals / Non-Goals

**Goals:**

- A user who keeps secrets in the keychain of macOS or in the Secret Service of Linux uses oshbx without `pass`.
- The core, `plugins/pass` and the package of oshbx don't change.
- OpenShell gets the credential as it gets one from `pass`.
  The sandbox doesn't get it.

**Non-Goals:**

- A chain of plugins for one credential.
  `pass` stops the setup on a credential it has no entry for, and it sorts between the two new plugins.
  A chain is a change to the protocol of `setup`.
- A `diagnose` hook, a layer, a volume or a network rule.
  `plugins/pass` declares none, and the sandbox doesn't get a credential.
- Other stores of secrets with a tool of their own.
  Each can become a plugin with one tool, as these two.

## Decisions

### 1. One plugin per tool, and no probe

`plugins/keychain-macos` handles `security` and `plugins/secret-service-linux` handles `secret-tool`.
Each `plugin.sh` declares its `secret` hook, as `plugins/pass` does.
The name of each plugin says its tool and its OS, since each works on one OS where the other plugins work on any.
A user links the plugin of the keyring the host has, because each keyring has one tool whatever the backend.
The code doesn't branch on the OS or on the backend of the Secret Service.
A plugin whose tool isn't on PATH steps aside or stops (decision 2).

*Alternative:* one `keyring` plugin that checks `command -v security` and picks a tool.
It breaks the rule "each handle one tool" in the Purpose of `bundled-plugins`, and the user can't choose.
The check itself is harmless, since `command -v` runs nothing.
It is dropped for the structure, since the request asked for a full separation of concerns.

*Alternative:* `keyring-linux` and `keyring-macos`, which group the two in a listing.
Those names sort the Linux plugin first.
With both linked on a Mac, the Linux plugin would stop the setup first, since it reports its missing tool (decision 2).
It would do so before oshbx asks the macOS plugin.

*Alternative:* a library for each keyring, as the `keyring` package of Python and of Go.
Its runtime would be a new dependency of the package of oshbx.

### 2. The status of a hook without its tool

`keychain-macos` returns 1.
`security` comes with macOS, and nothing installs it.
The credential goes to the next plugin then, as for any credential a plugin doesn't give.
With `keychain-macos` and `secret-service-linux` linked,
the same links read the keychain on a Mac and the Secret Service on Linux.
That needs the macOS plugin to sort first, which the names give (decision 1).

`secret-service-linux` returns 2 after it prints the package that has `secret-tool`.
The tool is a package the user installs.
Without that message, a Linux host without the package would end on the generic message of `setup`,
which doesn't mention the package.

*Alternative:* both return 1.
On a Linux host without the package, the setup then ends with the generic message of `setup`.
The user has to find the package by hand.

### 3. The entry and the commands

The entry has service `openshell` and account `NAME`, where `pass` has `openshell/NAME`.
`NAME` is the variable a profile names in its `env_vars`.

- `keychain-macos` reads `security find-generic-password -s openshell -a NAME -w`.
  A missing entry gives `security add-generic-password -U -s openshell -a NAME -w`.
- `secret-service-linux` reads `secret-tool lookup service openshell username NAME`.
  A missing entry gives `secret-tool store --label="openshell NAME" service openshell username NAME`.

Both commands that add an entry end without a value.
`-w` as the last argument makes `security` ask for the password,
and `secret-tool store` reads the password from the terminal.
A value on a command line would go into the history of the shell and into the list of processes, which `setup` forbids.
`-U` makes the command update an entry that already exists, and add one otherwise.
The READMEs of the plugins give the same two commands.
Each README has a section "Set a credential" for the credentials of the two bundled profiles,
and its commands name `ZAI_CODING_PLAN_API_KEY` and `ANTHROPIC_API_KEY`.
Next to those two commands goes the one that removes an entry: `security delete-generic-password -s openshell -a NAME`,
and `secret-tool clear service openshell username NAME`.
The section says to run the command that adds an entry again to replace a key.
`secret-tool store` replaces an entry that has the same attributes, as `-U` does.
The commands run in a terminal of a desktop session, where the keychain or the Secret Service answers,
and the section says so.

### 4. The messages of a failure

`security` exits 44 when the keychain doesn't have the entry, says its man page.
The message of the hook gives the command that adds the entry.
Any other status, as when the user denies access to the keychain,
gives a message that says the keychain can't show the entry.

`secret-tool lookup` exits 1 when the Secret Service doesn't have the entry, and again when no service answers,
as over SSH without a desktop session.
One message covers both and gives the command that adds the entry.

*Alternative:* asking the session bus whether a Secret Service runs, with `busctl` or `gdbus`.
That adds tools to depend on, to tell apart two cases that one message covers.

### 5. Tests with mocks, like those of `pass`

`tests/bin/security` and `tests/bin/secret-tool` log their call to `$MOCK_LOG` and answer from the environment:
`MOCK_SECURITY_TOKEN`, `MOCK_SECURITY_RC`, `MOCK_SECRET_TOOL_TOKEN` and `MOCK_SECRET_TOOL_RC`.
The tests in `tests/bundled-plugins.bats` follow the three of `pass` and add the case of a tool that's missing.

The case of a missing tool needs a PATH without the tool.
The mock of `tests/bin` sits on the PATH of every test, next to the mock of OpenShell.
For that, a helper in `tests/bundled-plugins.bats` replaces each directory of PATH
that has the tool by links to its other entries.
The test then holds on macOS too, where `/usr/bin` holds `security` next to the tools oshbx needs.
To leave that directory out would take the tools with it.

*Alternative:* a real keychain in CI.
A Linux runner has no Secret Service, and `test-macos` runs on a push to `main` alone.

## Risks / Trade-offs

- [This was planned without a keychain to run on] → Both tools' sources and man pages give the statuses and the prompts.
  A hand check on a Mac and on a Linux desktop is in the follow-up of the workflow.
  Where `security` gives another status for a missing entry, the hook says that the keychain can't show the entry.
  The setup still stops, without the command that adds the entry.
- [The package of `secret-tool` has another name elsewhere] → The message gives `libsecret-tools`,
  the Debian and Ubuntu name, and the tool itself.
  A user of another distribution finds the package by the tool.
- [`pass` sorts between `keychain-macos` and `secret-service-linux`,
  and stops on a credential it lacks] → `README.md` says to link one plugin that gives credentials.
- [An unlocked keychain gives its entries to any process of the user,
  without a prompt] → A property of both. oshbx doesn't change it: it reads an entry once per `oshbx setup`.
  The READMEs leave it out.
- [`oshbx-anthropic-profile` edits `README.md` too] → It landed before this change, as commit `6f35cfb`.
  It brought the line on the examples of profiles and a line of `agents/claude/README.md`,
  but no sentence after the snippet on the key of Anthropic.
  This change adds rows to the table and a comment to the snippet, and task 4.3 changes that line alone.
