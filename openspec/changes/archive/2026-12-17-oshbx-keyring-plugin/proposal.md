# Proposal

## Why

`plugins/pass` gives the credentials of the profiles, and no other bundled plugin does.
A user who keeps secrets in the keychain of macOS
or in the Secret Service of Linux has to copy each one into `pass`. oshbx reads a secret from `pass` alone.
Each keyring has one command-line tool: `security`, on every Mac, and `secret-tool`, a package on every distribution.
Whatever answers the Secret Service behind it, the tool stays the same.

## What Changes

- **`plugins/keychain-macos` gives the credentials of the profiles from the keychain of macOS.**
  It reads each one with `security find-generic-password -s openshell -a NAME -w`.
  Where `security` isn't on PATH, its hook returns 1, and oshbx asks the next plugin.
- **`plugins/secret-service-linux` gives the credentials of the profiles from the Secret Service of Linux.**
  It reads each one with `secret-tool lookup service openshell username NAME`.
  Where `secret-tool` isn't on PATH, the setup stops and says which package has it.
- **Both find an entry as `pass` does**: service `openshell` and account `NAME`, the twin of `openshell/NAME`.
  A missing entry stops the setup, and oshbx prints the command that adds it.
- **The README of each plugin says how to set a credential.**
  It gives, for `ZAI_CODING_PLAN_API_KEY` and `ANTHROPIC_API_KEY`, the commands that add an entry and remove it.
  `README.md` names the three plugins that give credentials.
  The README of `claude` no longer says that the key of Anthropic goes into `pass` alone.
- **Each plugin handles one tool, as every bundled plugin does.**
  The name of each plugin says its tool and its OS, since each works on one OS where `pass` works on any.
  Neither probes for the OS or for a backend.
  The core and `plugins/pass` stay as they are, and each plugin declares neither a layer, a volume, or a network rule.
- **A user links one plugin that gives credentials.**
  Each one stops the setup on a credential it has no entry for, and `pass` sorts between the two new ones.
  With `pass` and `secret-service-linux` both linked on Linux, `pass` answers first.

Nothing is **BREAKING**.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `bundled-plugins`: two requirements say what each new plugin gives in its `secret` hook.
  They also say what happens where the tool is missing, and where the keyring can't show the entry.

## Impact

- **Code:** `plugins/keychain-macos/plugin.sh` and `plugins/secret-service-linux/plugin.sh` are new.
  The core and `plugins/pass` stay as they are.
- **Tests:** `tests/bundled-plugins.bats`, with the new mocks `tests/bin/security` and `tests/bin/secret-tool`.
- **Docs:** `plugins/keychain-macos/README.md`, `plugins/secret-service-linux/README.md`,
  `README.md` and `agents/claude/README.md`.
- **Specs:** `bundled-plugins`.
- **No new dependency.**
  The package of oshbx stays as it is: each plugin calls a tool that the host has already,
  or that the user installs alone.
- **The tests mock both tools.** This checkout has neither.
  The commands the plugins run come from the source of the tools and from their documentation.
  Neither command ran on a real keychain yet.
