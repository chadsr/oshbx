# Proposal

## Why

An agent that helps someone set up oshbx, or write a plugin for it, has to read the whole guide before it can act.
The guide says what oshbx does, but no page fits the situation at hand by itself.
It also lacks a line that marks where an agent must stop and let the user decide.
Without that reading an agent falls back on a guess at the command.
It edits a bundled plugin to change one line.
It turns a plugin on with `--yes` before the user saw the wants of the plugin.

`oshbx-config` gives an agent the answer at the moment of a setup or of a change to the configuration.
`oshbx-plugin` gives it the answer at the moment it writes a plugin.
Each goes from what the user wants to the command, and states the rules that keep the user in charge.
Each fits in one file and never points to the guide.
A file that short can be checked against the code of oshbx in one sitting.

## What Changes

- **`skills/oshbx-config`, the skill for the configuration.**
  An agent finds in it the command for what the user wants, from a first setup to a line changed with a drop-in.
  The rules that keep the user in charge are in it too.
- **`skills/oshbx-plugin`, the skill for writing a plugin.**
  An agent finds in it the files of a plugin, every key of a conf with what oshbx refuses.
  It also finds the hooks with what each returns, the rules of a layer and of a network fragment, and the drop-ins.
  It shows one plugin in full and the checks to run before the user turns a plugin on.
- **The user stays in charge.**
  `oshbx-config` has the agent run `oshbx plugins enable --yes` when the user asks for it.
  It has the agent change a bundled plugin with a drop-in and never with an edit.
  A drop-in of a bundled plugin goes to the user first, because oshbx doesn't ask for one.
- **Each skill works on its own and keeps to 200 lines.**
  One file, `SKILL.md`, with no pointer to `docs/` or to the site of the guide.
- **A test reads the skills.**
  `tests/skills.bats` checks the front matter of each and that each contains one file.
  It also checks the count of lines and that nothing points to the guide.
  Through `oshbx plugins wants`, it checks that oshbx accepts the plugin the skill shows.
- **A package doesn't contain a skill.**
  `.gitattributes` marks `/skills` `export-ignore`.
- **`AGENTS.md` says what a change keeps in sync.**
  One line under Conventions: code, docs and skills change together,
  and a change to what oshbx does updates `docs/` and `skills/` in the same change.
- Non-goals: installing a skill for a user, and a skill for the agent in the sandbox.
  The package without the guide comes in `oshbx-package-without-docs`, a change of its own.

The change doesn't break anything.

## Capabilities

### New Capabilities

- `skills`: the skills the repository keeps for an agent on the host that sets oshbx up or writes a plugin for it.
  What each covers, and that the user stays in charge of what runs.
  It also says that oshbx accepts the plugin the skill shows.

### Modified Capabilities

- None.

## Impact

- **Code:** none.
  New: `skills/oshbx-config/SKILL.md` and `skills/oshbx-plugin/SKILL.md`.
  `.gitattributes` gains `/skills export-ignore`.
- **Tests:** `tests/skills.bats`, new.
  It reads the two files and runs `oshbx plugins wants` on the example.
- **Docs:** none.
  The README and the pages of the guide don't change.
- **Conventions:** `AGENTS.md` gains one line under Conventions.
  It doesn't change a spec, because a convention guides an agent and a test can't see it.
- **Lint:** `vale` and `rumdl` read the two skills as any other page of markdown.
- **Packaging:** a package and a tarball don't contain a skill.
  The rest of a package doesn't change here.
- **Order:** `oshbx-package-without-docs` applies before or after this change.
  Neither needs the other.
