# push Specification

## Purpose

A push puts the host's branch and working tree, uncommitted edits included,
into the sandbox's checkout before an agent runs. oshbx records what it pushed so that the work can come back.

## Requirements

### Requirement: What goes in

A push SHALL send the host's branch and working tree, uncommitted edits included.
A file the host deleted since the last commit SHALL disappear from the sandbox too.
A path that git ignores SHALL go in when `--with` names it on that command, or `oshbx.with` names it for the repository,
and at no other time.

#### Scenario: A deleted file

- **WHEN** the host deleted a committed file
- **THEN** the sandbox's checkout no longer holds it after the push

#### Scenario: A staged rename

- **WHEN** the host staged a rename
- **THEN** the old path no longer exists in the sandbox and the new path is there

#### Scenario: An ignored file stays home

- **WHEN** the host's working tree holds a file that git ignores, and neither `--with` nor `oshbx.with` names it
- **THEN** the file isn't in the sandbox after the push

#### Scenario: A link to a directory

- **WHEN** the host's tree contains a link to a directory
- **THEN** it goes in as a link, and nothing of the directory it points to goes in

#### Scenario: A file behind a filter

- **WHEN** the host's tree contains a file that goes through a clean filter
- **THEN** it goes in as it's on disk, and the push doesn't warn about it

#### Scenario: A detached HEAD

- **WHEN** the host has a detached HEAD
- **THEN** the checkout in the sandbox has a detached HEAD at the same commit,
  and a commit of the agent moves the HEAD of the host

### Requirement: Commits go in as a bundle

When the sandbox doesn't hold the host's commit,
the commits SHALL go in as a git bundle with what the sandbox lacks. oshbx SHALL make the checkout from it.
Otherwise oshbx makes the checkout from the commit the sandbox already has.

#### Scenario: A new commit on the host

- **WHEN** the host made a commit since the last push
- **THEN** the push uploads a bundle with it in, and the sandbox's checkout is at that commit

### Requirement: A new checkout

The sandbox's checkout SHALL copy the host's branch:
oshbx checks it out by force and removes untracked files. git SHALL ignore `.oshbx-sync-out/` in that checkout.
A new checkout SHALL be in the object format of the repository on the host, SHA-1 or SHA-256.

#### Scenario: Untracked files in the sandbox

- **WHEN** the agent left an untracked file in the checkout and a push runs
- **THEN** the file no longer exists after the push

#### Scenario: A repository in the SHA-256 object format

- **WHEN** the repository on the host is in git's SHA-256 object format
- **THEN** the checkout oshbx makes is in that form, and commits go in and come back

#### Scenario: A checkout in another object format

- **WHEN** the sandbox contains a checkout in another object format than the repository on the host
- **THEN** a push makes it anew, in the object format of the repository

### Requirement: Submodules go in as plain files

A submodule, and a repository cloned inside the checkout, SHALL go in as a plain directory,
read as a git of their own reads them.
That means what they track, and what they ignore by their own rules.
No `.git` SHALL go in, at any depth. oshbx SHALL remove the previous copy of a submodule first.

#### Scenario: A submodule

- **WHEN** the host's tree contains a submodule
- **THEN** the sandbox's checkout holds it as plain files, and no `.git` is inside

#### Scenario: A repository cloned inside the checkout

- **WHEN** the host's working tree holds a repository cloned inside the checkout that isn't tracked
- **THEN** its files go in, without its `.git`, and the push doesn't fail on a file git can't upload

### Requirement: A push pulls first

A push into a sandbox that has a state file SHALL pull first.
It SHALL stop when that pull fails, or ends in conflicts that aren't resolved.

#### Scenario: Unresolved conflicts

- **WHEN** the last pull left conflicts that aren't resolved
- **THEN** the push stops and says to resolve them first

### Requirement: Emptying the state before the upload

The upload makes the sandbox's checkout anew.
Before it, oshbx SHALL empty the state file.
That way a push that fails after its pull doesn't offer a tree as the base of the next pull.

#### Scenario: A push that fails after its pull

- **WHEN** the pull before a push succeeds and a later step of the push fails
- **THEN** the state file is empty, and the push can run again

### Requirement: An empty checkout isn't uploaded

oshbx SHALL NOT upload an empty checkout.
What the agent adds there comes back with the pull.

#### Scenario: No files

- **WHEN** the host's tree is empty
- **THEN** oshbx doesn't upload, and an edit the agent makes still comes back

### Requirement: Recording the pushed tree

After the upload and the hooks, oshbx SHALL record as the base of the next pull the tree the sandbox reports.
It SHALL accept a tree id and nothing else.
Anything else SHALL stop oshbx, which gives the reason and keeps the text out of the state.

#### Scenario: Not a tree id

- **WHEN** the sandbox prints something other than a tree id
- **THEN** oshbx stops and gives the reason.
  The state file doesn't contain a tree

### Requirement: Naming the files the upload left out

oshbx SHALL name, as a warning that never stops the push, the files the upload left out or changed.
The warning lists at most 20 of them, and the number of the rest.

#### Scenario: Files left out

- **WHEN** the upload left a file out of the sandbox
- **THEN** the push warns and names the file

#### Scenario: All carried

- **WHEN** the sandbox contains every file as it's on the host
- **THEN** the push says nothing of it

#### Scenario: A tree new to the host

- **WHEN** the sandbox's tree isn't one the host has and oshbx left files out
- **THEN** they're named all the same

### Requirement: The git identity goes along

oshbx SHALL copy the host's `user.name` and `user.email` into the sandbox's checkout, each that has a value.
That way the agent's commits have the user as author.

#### Scenario: Both set

- **WHEN** the git configuration of the host specifies a user
- **THEN** the sandbox's checkout names the same user after the push

### Requirement: The origin goes along

After each push, each checkout in the sandbox SHALL have the `origin` of its repository on the host.
That is its URL, without the user and the password that are in it.
Where the host has none, the checkout SHALL have none.
What an agent made of `origin` before SHALL not remain.

#### Scenario: The host has an origin

- **WHEN** the repository on the host has an `origin` and an agent changed `origin` of the checkout in the sandbox
- **THEN** after a push, `origin` of the checkout is the URL of the host

#### Scenario: The host has none

- **WHEN** the repository on the host has no `origin` and an agent added one to the checkout in the sandbox
- **THEN** after a push, the checkout in the sandbox doesn't have one

#### Scenario: A password in the URL

- **WHEN** the URL of `origin` on the host has a user and a password
- **THEN** the checkout in the sandbox gets the URL without them

### Requirement: The state after a push

A push SHALL record in the state file the branch, the host's commit and the pushed tree.

#### Scenario: After the upload

- **WHEN** a push ends
- **THEN** the state file gives the branch, the commit, and the tree that went in

### Requirement: The sandbox must start

A push SHALL start the sandbox.
For one that no longer exists oshbx SHALL clear the state and say to run `oshbx` again.
For one oshbx can't read, the message SHALL say so.

#### Scenario: Gone

- **WHEN** the sandbox no longer exists when a push runs
- **THEN** the push stops and clears the state, and oshbx says to run `oshbx <dir>` to create it again

#### Scenario: Unreadable

- **WHEN** OpenShell can't say whether the sandbox exists
- **THEN** the push stops and names that, and doesn't call the sandbox gone

### Requirement: The ignored paths a push sends

A push SHALL send each path that git ignores and that `--with` names on that command or `oshbx.with` names
for the repository.
Each SHALL go in at its path in the repository, as the tree goes in: a link as a link.
A repository below an ignored directory goes in as plain files, without its `.git`.

#### Scenario: A file

- **WHEN** `oshbx push --with .env` runs and the repository ignores `.env`
- **THEN** the sandbox's checkout holds `.env`, with the content it has on the host

#### Scenario: A directory

- **WHEN** `oshbx push --with secrets` runs and the repository ignores `secrets/`
- **THEN** the sandbox's checkout contains every file below `secrets` that is on the host, each at its path

#### Scenario: Both sources

- **WHEN** `oshbx push --with .env` runs and `oshbx.with` names `secrets` for the repository
- **THEN** the sandbox's checkout holds both

#### Scenario: A path that isn't ignored

- **WHEN** `oshbx push --with README.md` runs and git doesn't ignore `README.md`
- **THEN** the push sends `README.md` as it does without `--with`, and says nothing of it

#### Scenario: A link

- **WHEN** `--with` names a link that the repository ignores, to a file outside the repository
- **THEN** it goes in as a link, and nothing of the file it points to goes in

#### Scenario: A repository below an ignored directory

- **WHEN** `--with` names an ignored directory that holds a repository of its own
- **THEN** the repository's files go in as plain files, and no `.git` is below that directory in the sandbox

#### Scenario: The project alone

- **WHEN** `oshbx push --with .env` runs and a plugin syncs an extra checkout
- **THEN** `.env` goes into the project's checkout alone, and the extra checkout gets nothing for it

#### Scenario: An extra checkout with paths of its own

- **WHEN** a push runs, and the `oshbx.with` of an extra checkout's repository lists a path
- **THEN** that path goes into that extra checkout alone, and nowhere else

### Requirement: How git reads a name and a pattern

A name SHALL go to git as it is written.
A name with a wildcard SHALL be a pattern that git reads as a shell glob: `*` and `?` SHALL NOT match a slash,
and `**/` SHALL match the directories below.
A pattern SHALL select files.

#### Scenario: A name read as written

- **WHEN** `oshbx push --with :notes` runs and the repository ignores a file called `:notes`
- **THEN** the sandbox's checkout holds `:notes`

#### Scenario: A pattern

- **WHEN** `oshbx push --with 'secrets/*.pem'` runs, and the repository ignores `secrets/`,
  which holds `one.pem` and `old/two.pem`
- **THEN** the sandbox's checkout holds `secrets/one.pem` and doesn't hold `secrets/old/two.pem`

#### Scenario: A pattern with `**/`

- **WHEN** `oshbx push --with 'secrets/**/*.pem'` runs
- **THEN** the sandbox's checkout holds `secrets/one.pem` and `secrets/old/two.pem`

### Requirement: The sandbox's checkout ignores a sent path

The checkout in the sandbox SHALL ignore every path that a push sent and that git ignores on the host.
A path that the push named and that git doesn't ignore on the host SHALL go on there as it would without `--with`.

#### Scenario: Ignored by a rule the sandbox lacks

- **WHEN** the host ignores a path by a rule that isn't in the tree,
  as its global git configuration or `.git/info/exclude`, and a push sends it
- **THEN** the checkout in the sandbox ignores it, and `git status` there names nothing of it

#### Scenario: A path that isn't ignored

- **WHEN** `oshbx push --with notes.txt` runs, `notes.txt` is untracked, and git doesn't ignore it
- **THEN** `git status` in the sandbox's checkout lists `notes.txt`,
  and an edit the agent makes to `notes.txt` comes back with a pull

#### Scenario: A directory ignored in part

- **WHEN** `--with` names a directory of which git ignores some files alone
- **THEN** the checkout in the sandbox ignores those files, and `git status` there lists the others

### Requirement: A push stops on a path it can't send

A push SHALL stop before it uploads when a path that `--with` or `oshbx.with` names isn't on the host.
It SHALL stop when that path lies outside the repository or is the repository itself.
The message SHALL name the path and say why.
For a path that `oshbx.with` names, it SHALL give the command that takes the path out of the key.

#### Scenario: A path that isn't there

- **WHEN** `oshbx push --with .env` runs and `.env` isn't on the host
- **THEN** the push stops before an upload, with `.env` in its message

#### Scenario: A path outside the repository

- **WHEN** `oshbx push --with ../elsewhere/.env` runs
- **THEN** the push stops before an upload, with the path as outside the repository in its message

#### Scenario: A directory above the repository

- **WHEN** `oshbx push --with ..` runs
- **THEN** the push stops before an upload, with the path as outside the repository in its message

#### Scenario: The repository itself

- **WHEN** `oshbx push --with .` runs
- **THEN** the push stops before an upload,
  with the path in its message and with the reason that every ignored path would go in

#### Scenario: A path that a key names

- **WHEN** `oshbx.with` names a path that isn't on the host, and a push runs
- **THEN** the push stops before an upload,
  with the path in its message and with the command that takes it out of `oshbx.with`

### Requirement: A push stops on a pattern that can't go in

A pattern of wildcards, slashes and dots alone SHALL stop the push before it uploads.
`*` and `./*` are such patterns.
A pattern SHALL stop the push when git doesn't ignore a path under it.
It SHALL stop it when the pattern matches a directory and nothing below that directory matches.
The message SHALL name the pattern and say why.

#### Scenario: A pattern that is wildcards alone

- **WHEN** `oshbx push --with '*'` runs
- **THEN** the push stops before an upload, with the pattern in its message

#### Scenario: A pattern without a match

- **WHEN** `oshbx push --with 'keys/*.pem'` runs, and git doesn't ignore a path under `keys/`
- **THEN** the push stops before an upload, with the pattern in its message

#### Scenario: A pattern that matches a directory and nothing below it

- **WHEN** `oshbx push --with 'doc*'` runs, the repository ignores `docs/` as a whole and `doc.md`,
  and nothing below `docs/` matches
- **THEN** the push stops before an upload, and its message says to name the directory

### Requirement: A sent path stays in the sandbox

A path a push sent SHALL stay in the checkout of the sandbox across the pushes that follow, whether or not they name it.
A push that names it SHALL send it as it is on the host then.

#### Scenario: A later push without it

- **WHEN** a push sent `.env`, and a later push runs without `--with` and with no `oshbx.with` for the repository
- **THEN** the checkout still holds `.env`, as the earlier push sent it

#### Scenario: A later push that names it

- **WHEN** a push sent `.env`, `.env` changed on the host, and a later push names it
- **THEN** the checkout holds `.env` as it is on the host
