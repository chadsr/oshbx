# Design

## Context

See proposal.md for the reason to send ignored paths.
The change builds on:

- **A push stages what git lists.**
  `stage_dir` in `lib/oshbx/sync.sh` copies the files that `git ls-files --cached --others --exclude-standard` names,
  one `cp` per directory, into `$WORK/upload/<name>`.
  A repository nested in the checkout is listed by its directory alone, with a trailing slash,
  and goes in through `stage_dir` again, or through `tar --exclude=.git` when it has no `.git` to read.
  One `up "$STAGE" /sandbox --no-git-ignore` sends the stage, so OpenShell's `.gitignore` filter is off.
- **`prepare` in `lib/oshbx/sandbox.sh` makes the checkout anew on every push.**
  It checks out by force, puts `/.oshbx-sync-out/` into `.git/info/exclude` of the checkout, runs `reset --hard`,
  and `clean -qfd`, which leaves a path the checkout ignores.
- **The tree oshbx reads back is built with `git add -A` through a scratch index** (`worktree_tree`),
  so a path the checkout ignores is in no tree: not in the one `pull` merges, nor in those `unsynced`,
  `holds_work` and `keep_tree` compare.
- **The sandbox has no global git configuration**, and a `.git/info/exclude` of its own.
  A path ignored here by either alone is plain untracked there.
- **`push` runs for the project, and again for each extra checkout**, in a subshell of `in_checkout`,
  with the top level of that checkout as the working directory.
- **`git config --local --get-all <key>`** prints each value on a line and exits with 1 for a key without a value.
  It reads the local configuration of the repository alone.
- **Options stand right after the command word**
  (`pull --force`, `prune --volumes`), parsed before any plugin loads, and any other option is the usage.
- **The completion scripts in `completions/` go by position**
  (the first word, the second, the third) and offer directories alone for a path.
- **`git ls-files --others --ignored` lists a directory that it ignores as a whole file by file,**
  and a repository nested in the checkout as its directory alone.
  With `--directory`, the directory ignored as a whole is one entry too.
- **Git reads a path with `*` matching a slash, unless the path has the `glob` magic.**
  With that magic, `*` and `?` stay in their directory and `**/` reaches below, as in a shell.

The requirements are in `specs/`, which this document doesn't restate.

## Goals / Non-Goals

**Goals:**

- One list of paths, from the two sources, that the push of a checkout sends and the checkout in the sandbox ignores.
- A path that can't go in stops the push before the sandbox is touched.
- A pattern does what it reads like: `*` stays in its directory.
- Nothing new in the configuration folder: no plugin and no new hook.

**Non-Goals:**

- A path outside the repository.
  `oshbx_copy_in` and `oshbx_mount` are for the rest of the sandbox.
- Taking a sent path out of the sandbox, or bringing its edits back.
- Telling the agent that a path was sent.
  `lib/oshbx/sandbox.AGENTS.md` stays as it is.
- A question before the push, or a flag that overrides a refusal.
  A refusal says what to do instead.

## Decisions

### 1. Two sources, one list, read in `push`

`push` reads `oshbx.with` of the repository in its working directory and the paths of `--with`,
and makes one list of them, relative to the top level.
An extra checkout gets the list of its own repository, since `push` runs there too,
and `in_checkout` empties the paths of `--with` as it sets `SKIP_PUSH_HOOKS`, since the flag is for the project.
*Alternative: reading the key in the entry point.*
The entry point resolves the project alone, and the key would have to reach an extra checkout by hand.
*Alternative: a plugin with a `push_post` hook, as an example in the docs.*
A plugin is on for every repository, so it would upload `.env` from any repository that has one.
That is the blanket the key stays away from, and a hook runs after the checkout was made anew.

### 2. The repository's local git configuration holds the stable subset

`git config --local --add oshbx.with .env` is one command, per repository, and git stores it under `.git/config`,
which a clone doesn't get: a repository can't hand out a list of what the sandbox of a clone receives.
`--local` skips the global and the system configuration, so a setting outside the repository doesn't apply.
Each path is relative to the top level, since the key is written once and read from wherever the push runs.
The specification of `configuration` says oshbx reads its configuration from one folder and from nowhere else.
The delta makes `oshbx.with` the one exception, a setting of one repository and not of the machine.
*Alternative: the `config` file of the configuration folder.*
It is the same for every repository, and each of its lines has one value.
*Alternative: a committed file that lists paths.*
Whoever writes a repository would then set what the sandbox of a clone receives.
*Alternative: a file under `.git/info/`.*
A format of its own, for what git already stores per repository.

### 3. Git lists what goes in, and the entries join the lists `stage_dir` copies

For the paths of the two sources, `git ls-files -z --others --ignored --exclude-standard -- <paths>` names each ignored
file below them, and a repository nested in one as its directory alone, the forms `stage_dir` already handles.
At the top level of a checkout, `stage_dir` adds the entries to `listed` and to `repos`.
The copy per directory, the links that remain links,
and the repositories that go in without their `.git` are then those of the tree, and no code copies a path of its own.
A named path that git doesn't ignore lists nothing, and the push goes on: the path is in the tree already.
`with_paths` makes the listing in `push`, before the sandbox starts, and `stage_dir` reads it.
Each name goes to git as `:(literal)<path>`,
so a name that starts with `:` is read as written and git's own syntax isn't a second way to write a pattern.
A name with a wildcard is a pattern, and goes as `:(glob)<pattern>`.
The entry point doesn't check that a pattern is there, since a pattern isn't the name of a file.
A pattern selects files, and a directory goes in by its name.
When a pattern matches a directory and nothing below it, the push stops, with a message that says to name the directory.
Each pattern is listed on its own, so that the message tells which pattern stopped the push.
*Alternative: the pattern as git reads a path by default.*
There `*` matches a slash, so `'*.pem'` would send every `.pem` of the repository.
*Alternative: copying each path of the list as it is.*
A directory would need a copy of its own, and a nested repository would bring its `.git` along.
A link would be followed or kept, depending on the copy.

### 4. A path that can't go in stops the push before the sandbox starts

git exits with 0 and lists nothing for a path that doesn't exist, so oshbx checks the path itself:
where `--with` is parsed, against the directory oshbx runs in, and for the key at the top of `push`,
before `start_sandbox`.
A path outside the repository makes git fail, and oshbx names it as outside.
A directory that is the repository itself is refused, `.` and `./` too, with that reason.
It would send every ignored path of the repository, and the line `/.` in the sandbox would hide none of them.
`..` is named as outside too.
A directory whose top level isn't the checkout goes in only as a repository of its own.
A pattern is refused when it consists of wildcards, slashes and dots alone, as `*` or `./*`,
since it would send every ignored path of where oshbx runs.
It is refused when git doesn't ignore a path under it, as a misspelt path is.
The message for a key gives `git config --local --unset oshbx.with <path>`,
which takes that path alone out of a key that holds others too (`--unset` without a path fails then).
*Alternative: a warning, as for the files the upload leaves out.*
A misspelt path would leave the agent without the file, with the user to find that out from the agent.
*Alternative: a question before each push, answered with `y` or `n`.*
With the key set to `.`, the question would come up on every push, and the `y` would become a habit.
*Alternative: a flag that overrides a refusal.*
It would be the blanket behind another word, and a refusal already says what to do instead.

### 5. `prepare` takes what git ignores, and the checkout in the sandbox ignores that

`prepare` gets the entries of a second listing after its four arguments
and puts each into `.git/info/exclude` of the checkout, as `/<entry>`, once, the way it puts `/.oshbx-sync-out/` there.
The second listing is the first with `--directory`.
There a directory that git ignores as a whole is one entry with a trailing slash.
The line of such a directory matches what is below it too.
A path that git doesn't ignore isn't in the second listing.
`prepare` doesn't write a line for it then.
With a line, an untracked file of the host was hidden in the sandbox.
An edit of it never came back.
The lines are written before `reset --hard` and `clean`, and never taken out.
A push without a path leaves the lines of the pushes before, so `clean -qfd` leaves what they sent in place.
That is one line per ignored directory and per ignored file outside one: a directory of thousands of files is one line.
A pattern that matches thousands of files gives as many, within the length of a command line.
*Alternative: the paths as they were named, a line per path.*
A directory ignored in part got a line for the whole of it, and so did a path that git doesn't ignore.
*Alternative: a line per listed file, from the listing without `--directory`.*
Thousands of lines, and as many arguments, for a directory ignored as a whole.

### 6. The flag stands right after the command word, and its paths are relative to where oshbx runs

The entry point reads the pairs `--with PATH` and `-w PATH` where it reads `pull --force`, before any plugin loads.
That keeps options where they are today: `oshbx --with .env claude` and `oshbx push --with .env`.
A command word after a pair is the usage, since the command word comes first or not at all.
Each path is made absolute where it is parsed.
In `push`, with the top level as the working directory, git makes it relative to the top level:
`rev-parse --show-prefix` of its directory, after `--show-toplevel` of that directory turned out to be the checkout,
which refuses a path outside the repository and one in a repository of its own.
*Alternative: a path relative to the top level, as for the key.*
Every other path on the command line of oshbx, and of git, is relative to where it runs.
Typed in `pkg/`, `--with .env` would point at the `.env` of the top level, and not at the one next to the user.

### 7. A session that joins doesn't send them, and says so

A session that joins doesn't upload, and `oshbx push` is refused while a session runs.
With `--with` on its command line, it prints one warning before its agent starts.
*Alternative: sending the paths into the sandbox of the running session.*
The edits of the running session stay because nothing is uploaded over them.

### 8. The completions skip the pairs

Each script drops every pair `--with PATH` or `-w PATH` before the words it looks at.
The rest goes by position as before.
For the value of the flag, the script doesn't offer a word of its own and the shell completes files: `.env` is a file,
and the scripts offer directories alone for `[dir]`.
*Alternative: completing files wherever oshbx takes a directory.*
`[dir]` resolves to the top level of a repository.

## Risks / Trade-offs

- [A sent path is a secret, and the agent reads it] → The user asked for that, for that path alone.
  Nothing of it comes back: the tree oshbx reads ignores it, and `discard`,
  `prune` and `rebuild` don't count it as work.
  A commit of it by the agent, with `git add -f`, arrives as that of any ignored path does.
- [A path sent once stops being ignored here, and stays uncommitted] → Its line in the sandbox keeps hiding it there,
  so an edit of it wouldn't come back.
  The push warns that the sandbox doesn't hold it as it's here.
  It ends when oshbx replaces the sandbox, or with `oshbx rebuild`.
- [A sent path stays in the sandbox] → A later push
  that doesn't name it leaves the version of the earlier push in the sandbox.
  The key is for a path that every push should send.
- [The upload leaves a sent path out] → `push_check` compares trees, which contain no ignored path on either side,
  so oshbx doesn't name it.
  An upload that fails ends the push.
- [A pattern in the key keeps matching] → Files that appear under the pattern later go in with the next push,
  when git ignores them.
  `git config --local --get-all oshbx.with` shows every pattern of the key.
- [The key of an extra checkout lists a path that can't go in] → The push of the project is complete by then,
  and nothing went into that checkout. oshbx stops before the upload of the checkout,
  and the message says how to take the path out.
- [A pattern matches a directory with a repository of its own] → Git lists such a directory alone
  and doesn't look inside.
  The repository goes in whole, as it does under a directory that was named.
