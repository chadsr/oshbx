# Proposal

## Why

A push sends what git lists, and gitignored paths are neither sent nor brought back.
That keeps secrets and local files home, and the sandbox then lacks what a project needs to run,
such as a `.env` or a local certificate.
One way around it today is to stop ignoring the path, which puts it in the tree.
Another is to write a plugin.
A plugin is on for every repository, so one that uploads `.env` sends it from every repository on the machine,
with nothing said for that repository.

## What Changes

- **A push sends the ignored paths it's given.**
  `oshbx --with PATH` and `oshbx push --with PATH` (`-w`), repeatable,
  send the ignored paths named on that command alone.
  Each goes in at its path in the sandbox's checkout.
  PATH is a path inside the repository, or a pattern in quotes.
- **A pattern goes in as a shell glob.**
  `oshbx --with 'secrets/*.pem'` sends those files alone, and `**/` reaches the directories below.
- **A repository lists the paths every push of it sends.**
  The repository's local git configuration stores them, one `oshbx.with` a path:
  `git config --local --add oshbx.with .env`. oshbx reads the local configuration alone,
  so a setting outside the repository doesn't apply.
- **The sandbox ignores a sent path there.**
  Its checkout ignores it as it ignores `.oshbx-sync-out/`.
  A pull brings nothing of it back: an edit the agent makes to it stays in the sandbox.
- **A push stops when a path can't go in.**
  That is a path that isn't there, one outside the repository or the repository itself.
  Wildcards alone make a pattern that stops a push too, as does a path that git doesn't ignore under one.
  A pattern that matches a directory and nothing below it stops the push too.
  For a path a key names, the message says how to remove the key.
- **A session that joins sends none of them** and says so before its agent starts.

A sent path stays in the sandbox until oshbx replaces the sandbox.
Nothing is **BREAKING**.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `push`: "What goes in" sends the paths that `--with` and `oshbx.with` name.
  New requirements say where the paths go in and how git reads a pattern.
  They say that the sandbox's checkout ignores them and which rules of the tree they keep.
  They also say when a push stops on a path or on a pattern.
- `pull`: "Ignored paths aren't pulled" covers a path a push sent.
- `sessions`: "Joining a running sandbox" sends none of the paths `--with` names, and says so.
- `command-interface`: "Usage" accepts `--with PATH` and `-w PATH`, repeatable,
  after `push` and at the start of a session.
  "The with option" takes a path or a pattern.
- `configuration`: "One configuration folder" says oshbx reads its configuration from the one folder
  and from nowhere else.
  `oshbx.with` is a setting oshbx reads from elsewhere, so the requirement gets that one exception.
  A new requirement says where oshbx reads the setting from and what it contains.
- `shell-completion`: "Completion scripts" and "The words offered" offer `--with` and `-w`
  where `command-interface` accepts them.

## Impact

Code: `oshbx` for the option, `lib/oshbx/sync.sh` for `push`, `stage_upload` and `in_checkout`,
`lib/oshbx/sandbox.sh` for `prepare`, and the three scripts in `completions/`.
Tests: `tests/push.bats`, `tests/pull.bats`, `tests/sessions.bats`, `tests/command-interface.bats`,
`tests/shell-completion.bats`.
Docs: `README.md` and `docs/reference.md`, for the commands, pushes, the limits of the pull and of oshbx,
and the configuration of a repository.
Specs: `push`, `pull`, `sessions`, `command-interface`, `configuration`, `shell-completion`.
