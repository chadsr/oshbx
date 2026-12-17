# Design

## Context

See proposal.md for why.
The approach depends on these facts:

- A plugin that's on is a directory, or a link to one,
  directly under `agents/` or `plugins/` of the configuration folder.
  `load_plugins` in `lib/oshbx/plugin.sh` lists those folders one level deep,
  and `oshbx ls` and the completions read them the same way. oshbx treats an entry the same however it got there.
- The bundled agents and plugins are directories beside the entry point, in `agents/` and `plugins/`.
  `oshbx` resolves the folder of its own file into `OSHBX_ROOT`,
  and `resolve_base` in `lib/oshbx/lifecycle.sh` already looks in `$OSHBX_ROOT/bases`
  for a base the configuration folder lacks.
- `ls` and `halt` run before `load_plugins` and before `read_config`, so they work with nothing on.
  The dispatch of a command and the checks of its words are in the entry point.
- `tests/command-interface.bats` asserts the usage line word for word.
  `tests/shell-completion.bats` reads `COMMANDS` from the entry point and runs the script of bash as a function;
  the scripts of zsh and fish are read as text, since no check runs those shells.
- The completion scripts offer words without a help text. zsh shows one with `_describe`
  and fish with the description of a completion.
  The readline of bash shows none, and a script can't change that.
- `bases_there` in `lib/oshbx/lifecycle.sh` prints the names of the bases that exist, or `none` behind a space,
  for a message that offers a choice.
- A core file doesn't mention a tool: a test fails when it does.
  A message of the core can't say which plugin is for which tool.
- `oshbx-with-ignore-paths` is archived.
  The main spec of `shell-completion` has its scenarios of `--with`, and the delta of this change restates that text.
  `oshbx-keyring-plugin` and `oshbx-anthropic-profile` are in flight: both edit the snippet of the setup of the README,
  which task 6.1 rewrites.
- The working tree holds edits to the README,
  the three completion scripts and `docs/reference.md` that aren't committed.
  This change edits them as they are.

The requirements live in `specs/`, which this document doesn't restate.

## Goals / non-goals

**Goals:**

- One command, `oshbx plugins`, shows the state and turns a bundled agent or plugin on and off.
  The user types one word where a file had to be edited and a path had to be known.
- The configuration folder stays the one place that says what's on, so the loader, `oshbx ls`,
  the completions and the tests of every other command don't change.
- With no agent on, or with a plugin that fails to load, the user can't run anything.
  The message gives the command that fixes it.
- A user at the prompt sees what each command does, where the shell can show it.

**Non-Goals:**

- A list of names in `config`, or any second place that says what's on.
- A store of third-party plugins that would download and version them.
  A directory or a link of the user's stays the way to add one.
- An agent or plugin that's off for one repository alone.
- Names offered by the completions after `enable` and `disable`.
- A help text for the options of the completions.

## Decisions

### 1. A link that oshbx makes, and no list in `config`

`oshbx plugins enable` links the bundled directory into the configuration folder,
and `oshbx plugins disable` removes that link.
The meaning of "on" doesn't change otherwise.
*Alternative: a list in `config`, with the loader looking beside the entry point for a name that's on and not in the
folder.* That's the model of oh-my-zsh.
It makes two places say what's on, and every reader of the folder changes: the loader, `oshbx ls`, the completions,
and the tests, which put a bundled agent or plugin into the folder with `use_bundled` before each other command.
The archived design of `oshbx-core` refused a list file for the same reason.
*Alternative: the list alone, with nothing in the folder.*
The loader would have to know a plugin of the user's by a path then.

### 2. One command, `plugins`, with `enable` and `disable`

`oshbx plugins` prints the overview.
`oshbx plugins enable NAME...` and `oshbx plugins disable NAME...` act.
The entry point dispatches it as it does `ls` and `halt`.
`COMMANDS` gains one word for it, so one name fewer is lost to an agent.
A name is an agent or a plugin by where it exists: `agents/` before `plugins/`, when a name is bundled as both,
since one name can't be on as both.
The functions behind them go in `lib/oshbx/plugin.sh`, beside the loader.
*Alternative: `oshbx enable`, `oshbx disable` and `oshbx plugins` as three commands of their own.*
The user remembers more words for one act, and more names are lost to agents.
*Alternative: `oshbx plugin list`, `oshbx plugin enable NAME`, and `agent` beside it.*
It makes two word trees for one act, and a third word for what `oshbx plugins` alone prints.
The overview lists the agents too, since the user chooses them at the same setup.

### 3. The command runs before the loader

The entry point dispatches `plugins` as it does `ls` and `halt`: before `load_plugins` and before `read_config`.
It checks the words as it does for the other commands.
`plugins` comes alone, or with `enable` or `disable` and one name or more.
An option, or any other word, is the usage.
It works with nothing on and with a `config` that stops oshbx.
It also works with a plugin whose `plugin.sh` fails to load, which `oshbx plugins disable` removes then.
It sources no `plugin.sh`.
*Alternative: the command after the loader, with the hooks of a plugin.*
A plugin that fails to load would stop the command that turns it off.

### 4. `enable` checks every name, then links

For each name, in this order:

- It matches `^[a-z][a-z0-9-]*$`, or oshbx stops with the rule.
- It's bundled, or oshbx stops and points to `oshbx plugins`.
- A link there whose target is gone, or a file where the link would go, stops oshbx with the fix.
- An entry of the configuration folder that is a directory is reported as on already.
Then `mkdir -p` makes the folder of the kind, `ln -s --` links the bundled directory,
and each name gets its `==> enabled NAME`.
One bad name links nothing.
*Alternative: link as it goes, and stop at the bad name.*
A line of five names leaves the user to guess which three ran.

### 5. `disable` removes a link and nothing else

A link of the configuration folder goes, whatever its target, a link whose target is gone included:
that's what lets the loader run again.
A directory of the user's stays, and oshbx stops with the `rm -r --`
that removes it. oshbx checks the whole list of names before the first link goes.
*Alternative: a directory goes too, with a question or a `--force`.*
A directory contains the work of the user,
and a copy of a bundled plugin looks the same to the command as a plugin written at home.

### 6. The overview prints a line a name, in columns

`oshbx plugins` prints the columns `TYPE`, `ON`, `NAME` and `FROM`,
one line for each bundled agent and plugin and for each directory or link of the configuration folder,
each padded to its width.
`FROM` is `bundled` for one that's off and for a link to the bundled directory, and the path of the entry otherwise.
The `readlink -f` of BSD needs the target to exist, so a link whose target is gone gives its path.
The agents come first, and each kind is in name order.
An entry of the configuration folder stands for a bundled one of the same name.
*Alternative: tabs and no header, as `oshbx ls`.*
Names differ in length, so the last column would wander, and `bundled` says nothing without its column.

### 7. The bundled ones are found through `OSHBX_ROOT`

`plugin_list` reads the names in `$OSHBX_ROOT/agents` and `$OSHBX_ROOT/plugins`, beside the entry point.
A message that offers a name points to `oshbx plugins` and leaves the list to it,
since a message is one short sentence and the bundled plugins alone are six.
*Alternative: the folder of the tree as a setting of `config`.*
The entry point knows where it is already, as `resolve_base` relies on.

### 8. Each remedy gives the command, in one short sentence

A message that told the user to put a directory into the configuration folder says to run `oshbx plugins enable`.
That goes for the message that no agent is on, in `oshbx` and in `lib/oshbx/diagnose.sh`.
It goes too for the message that a driver plugin is missing, one that builds images or supports volumes,
in `lib/oshbx/lifecycle.sh` and in the diagnose.
A link whose target is gone says to run `oshbx plugins disable`, in `lib/oshbx/plugin.sh`.
The gateway that runs another driver says to disable the driver plugin that is on and then to enable another,
since two driver plugins that are on stop every command.
`template=` with a driver plugin on says to run `oshbx plugins disable` in place of removing the directory.
The first clause of each message stays, so that the tests that match it still find it.
Each message is one short sentence, with a second remedy in brackets where there is one.
*Alternative: the remedy prints the bundled names too.*
That made a message of two or three lines, where `oshbx plugins` prints each name with its state.

### 9. The completions name `plugins`, describe every command in zsh and fish, and stop at the names

`COMMANDS` ends with `plugins`, and each script offers it at the first word, in the order of `COMMANDS`.
After `plugins`, each offers `enable` and `disable`,
and nothing after those or after a name of them. zsh shows a help text beside each word with `_describe`,
and fish with the description of its completion.
The texts are the same in both, worded as the command tables of the README, and no text holds a colon,
which `_describe` reads as the end of a word. bash offers the words without a text,
since its readline doesn't show descriptions.
*Alternative: a help text for `plugins`, `enable` and `disable` alone.*
A menu of fourteen with three described words looks half done, and the other eleven cost a line each.
*Alternative: the bundled names after `enable`, and the ones that are on after `disable`.*
The scripts would have to know where oshbx is installed and what's on.
`oshbx plugins` prints both.

### 10. The delta specs restate the text of the main specs

`The words offered` of `shell-completion` is restated as the main spec has it, with the word after `plugins` added,
and the usage line of the tasks is the one of the entry point with `plugins [enable|disable NAME...]` appended.
`Usage` of `command-interface` isn't restated: its text is at the limit of 500 characters,
and the words `plugins` takes are a requirement of their own.

## Risks / trade-offs

- [A link dangles when the checkout moves or the package goes] → The loader stops and names the link, as it does today,
  and now says to run `oshbx plugins disable`.
  `oshbx plugins` lists the entry as `on`, which is what the loader makes of it.
- [Changes in flight edit the README] → Task 6.1 rewrites the snippet of the setup after `oshbx-keyring-plugin`
  and `oshbx-anthropic-profile`, if they are merged first.
- [The completions don't offer a name after `enable`] → The message of an unknown name
  and `oshbx plugins` print the names.
- [zsh and fish aren't run by a check] → Their scripts are read as text:
  the commands of the first word are compared with `COMMANDS`, and the help texts of the two scripts with each other.
  In each shell, by hand, the first word and the word after `plugins` are listed once before the archive.
- [bash has no help text in its completion] → It offers the words as before,
  and `oshbx` prints the usage for a word that's no subcommand.
- [A tree without `agents/` or `plugins/`, as the tests copy one] → `oshbx plugins` prints the header alone,
  `enable` refuses a name, and a test runs the commands from such a copy.
- [`oshbx plugins` lists a plugin that's on and fails to load as `on`] → The loader stops with its name,
  and `oshbx plugins disable` runs without the loader.

## Migration plan

None.
A directory or a link that's in the configuration folder stays on,
and a link that points into the tree of oshbx shows as `bundled`.
The setup of the README runs `oshbx plugins enable` in place of three `ln -s`, which make the same link.

## Open questions

- Whether the completions offer names after `enable` later, when a script knows the folder of the tree.
- Whether the options of the completions get a help text too.
- Whether `oshbx plugins` grows a form that a program reads, when something does.
