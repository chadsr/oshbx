# Design

## Context

See proposal.md for why.
What sets the approach:

- **The guide moves with every release, and it leaves the package.**
  A skill that sends the reader to a page, or that copies one, goes stale in silence.
  `oshbx-package-without-docs` takes `docs/` out of a package, and a link to it then dangles where oshbx gets installed.
  A skill says what oshbx does from its code, once and short (decision 2).
- **The description selects the skill.**
  Before an agent opens the file, it has the name and the description alone.
  Each description covers the situations of its own skill.
- **What oshbx asks and what it doesn't.**
  `oshbx plugins enable` asks for a plugin of the configuration folder alone, and `--yes` skips the question.
  Where no one can answer, oshbx answers no and prints `--yes`.
  A bundled plugin is trusted, and a drop-in of one runs without a question, whatever it adds.
  Every command but `ls`, `halt`, `plugins`, `help`, `-v` and `completion` stops on a plugin that has no record.
- **`oshbx plugins wants NAME` only prints.**
  For a plugin of the configuration folder it refuses a conf that oshbx refuses, with status 1.
  An agent can check a plugin it wrote with this command alone.
- **The agent on the host acts on what the user agreed to.**
  The folder of the configuration and the state folder record the plugins the user turned on and the wants they saw.
  An agent that writes there without showing what it writes replaces the user.
- **Lint.**
  `vale` reads a skill with the styles of the pages and fails it on an error.
  The `ai-tells` style rejects a list of three in a sentence, `holds` and `names` as verbs, `stands alone`,
  and a clause after `, so`.
  `rumdl` fills a line to 120 columns and breaks at a sentence.
- **Precedent.** `AGENTS.md` came without a spec.
  The repository tests the instructions of the agent in the sandbox,
  as `tests/bundled-harnesses.bats` reads `sandbox.AGENTS.md`.
  The skills get a spec on that ground, with a test where a test can see something.

## Goals / Non-Goals

**Goals:**

- An agent on the host sets oshbx up, or writes a plugin, without reading the guide first.
- The user sees and agrees to everything an agent adds to the configuration.
- A skill small enough to check against the code in one sitting.
- A test that fails when the example of a skill stops being a plugin oshbx accepts.
- A convention that keeps the skills and the guide in sync with the code.

**Non-Goals:**

- Installing a skill for a user, or sending one in a package or a tarball.
- A skill for the agent in the sandbox.
- A test of every sentence of a skill.
  The scenarios that say what a skill says get read instead.
- A question from oshbx for a drop-in on a bundled plugin.
  That belongs to a change to `plugin-trust`, if wanted.
- Tuning the descriptions with a loop.
  It needs a command-line tool this machine doesn't have, and a trigger set read by hand replaces it.

## Decisions

### 1. `skills/` at the root, split by job, opt-in

`skills/oshbx-config/SKILL.md` and `skills/oshbx-plugin/SKILL.md`.
`.gitattributes` marks `/skills` `export-ignore`, as it does `/tests` and `/openspec`.

A split by job keeps a question on the setup from loading the rules of writing a plugin.
Each description fires on its own job alone.

An agent that opens the checkout would get a skill from `.opencode/skills/` without a request.
Only a link gives a skill from `skills/` to an agent, made by a user where the agent on the host reads skills.

A package gives a user oshbx alone.

### 2. One file that never points to the guide, under 200 lines

Each skill contains `SKILL.md` alone.
It doesn't mention the guide, a path under `docs/` or the site.

A file beside the skill duplicates the guide, and the next change that forgets it leaves it wrong.
One file has one place to edit.

The skill for a plugin needs the table of the keys and the table of the hooks.
Under that cap it fits together with an example.

The test looks for `docs/` and for `github.io`, because a link to the guide starts with one of them.
A skill that has to mention the guide says the guide.

### 3. What `oshbx-config` contains, in this order

1. The rules that keep the user in charge (decision 5), before any command.
2. A table from what the user wants to the command, from a first setup to a line changed with a drop-in.
3. The keys of `config` and the files of its folder, with the state folder.
4. A key for a profile.
   The profile lists the variable, and the key takes its name from that variable.
   The credential plugin says which store has the value, and `oshbx setup` reads it.
5. `oshbx diagnose`, and a table from a symptom to its cause.
   The symptoms:
   - a login at each session
   - stopped sandboxes
   - a message on `allow_driver_config`
   - an error of `oshbx ls`

`oshbx plugins` prints the bundled plugins, and a copy in the skill goes stale at each plugin that comes.
The skill takes a few as examples and leaves the list to the command.

### 4. What `oshbx-plugin` contains, in this order

1. What makes a plugin a harness or a credential plugin, and the rules of its name.
2. The files a plugin can contain, and that a conf alone makes a plugin.
3. Every key of the conf with what oshbx refuses, then the expansions a value can contain.
4. The hooks with what each returns, and the functions and variables they get.
5. `sandbox.sh`, with `clean` and `after_push`.
6. The rules of a layer, checked with `check_image`.
7. The rules of a network fragment.
8. The drop-ins.
   A released plugin changes with a drop-in and never with an edit.
9. One plugin in full (decision 6).
10. The checks, in order: `oshbx plugins wants NAME`, then the user turns the plugin on, then `oshbx diagnose`.
    With a layer, `oshbx rebuild DIR` comes next, and `oshbx push DIR` last.

An agent that knows what oshbx refuses writes a plugin that passes `wants` the first time.
For that reason the skill gives the refusals beside the keys.

### 5. The rules that keep the user in charge, and why each

| Rule in `oshbx-config` | Why |
| --- | --- |
| `oshbx plugins enable --yes` when the user asks for it | It skips the one question oshbx has on a plugin. |
| Show `oshbx plugins wants NAME` before the user turns a plugin on | Without a terminal oshbx answers no. The user runs `enable` in a terminal. |
| A bundled plugin changes with a drop-in, never with an edit | The edit goes at the next update, and the record leaves it out. |
| A drop-in of a bundled plugin goes to the user first | A bundled plugin is trusted, and oshbx doesn't ask for its drop-ins. |
| A command line without a secret | `oshbx setup` reads a key through the credential plugin for that reason. |
| A command that stops or removes something runs when the user gives it | `stop`, `discard`, `prune` and `halt` act on sandboxes. |

An agent reads from the top, and a rule that follows its command arrives late.
The rules come first for that reason.

### 6. One plugin in full, and a test that runs it through oshbx

The skill for a plugin shows the smallest harness that keeps something:

```conf
# ~/.config/oshbx/plugins/notes/plugin.conf
description Notes of the repository, as its agent keeps them
harness notes --sandbox
persist /sandbox/.local/share/notes
copy ~/.config/notes /sandbox/.config/notes config.toml
instruct Keep the notes under /sandbox/.local/share/notes.
check_image notes
```

The first line gives the path of the file.
`tests/skills.bats` takes the first block fenced `conf` and gets the name from that line.
It writes the block to `plugins/NAME/plugin.conf` of the folder of the configuration
and runs `oshbx plugins wants NAME`.
Checked by hand in a scratch folder, it exits with 0 and prints the description first.

The example contains the keys an agent copies.
When a key changes, the test fails at the change that moved it.
The other scenarios say what a skill says, and a test of those sentences breaks at each rewording.

`wants` doesn't need a driver or a gateway.
The unit tests can run it.

### 7. The tests of `tests/skills.bats`

One test a tested scenario, with the name of its scenario and of the rule it belongs to:

- `skills: A skill for each job (The two skills)`
- `skills: The front matter of a skill (The front matter)`
- `skills: A skill works on its own (One file)`
- `skills: A skill works on its own (No way to the guide)`
- `skills: A skill keeps to 200 lines (The count)`
- `skills: The example of the plugin skill (The wants of the example)`

The scenarios that say what a skill says get read at review.

### 8. One line in `AGENTS.md`

The line goes under Conventions.
The quote below shows it.

> Keep code, docs and skills in sync: a change to what oshbx does updates `docs/` and `skills/` in the same change.

The rule guides an agent where a test can't look.
The line says `skills/` and not the two names, because a third skill shouldn't need the line to change.
`AGENTS.md` already has a line that says where a new command goes.
This one says when, and it follows that line.

## Risks / Trade-offs

- [A skill goes stale where no test looks] → 200 lines at most, the convention of decision 8, and a review of the diff.
  It reads each skill against the code.
- [A description fires too often or too seldom] → Read against a trigger set by hand.
  The user tunes it.
- [The `skills` plugin copies them into a sandbox] → It copies `~/.agents/skills`.
  A user who links them there gives them to the sandbox too.
  A sandbox doesn't contain oshbx, which makes a command fail at once.
  Open question 1.
- [`--yes` printed in a skill invites an agent] → It appears only in the line of its rule.
- [The test rejects `docs/` in a skill] → A skill says the guide.

## Open Questions

1. Where a user links the skills so that the agent of the host reads them
   and the `skills` plugin doesn't copy them into a sandbox.
