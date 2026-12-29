# Push and pull

A push sends your working tree to the sandbox, and a pull merges the work of the sandbox back into your working tree.

## What syncs, and when

| When | What oshbx does |
| --- | --- |
| A session starts first on the sandbox | It pulls the work still in the sandbox, then pushes your working tree |
| A session joins a sandbox that runs | It pulls, and it pushes nothing |
| The agent exits | It pulls, whatever the exit status of the agent |
| You run `oshbx push` or `oshbx pull` | That command runs. `oshbx pull` also works during a session, and oshbx refuses `oshbx push` then. |

A push sends your commits and your working tree as it stands, uncommitted edits included.
It leaves gitignored files out.
[Send a gitignored path](#send-a-gitignored-path) says how to send one.

A pull brings back what the agent changed,
as uncommitted edits on top of yours or as commits that move your branch forward.

## A push

`oshbx push` sends the working tree to the sandbox.
A session pushes before the agent starts.

- The git identity of the repository, `user.name` and `user.email`, goes along.

- The checkout in the sandbox gets the `origin` of the repository on the host too.
  Its URL leaves out the user and the password.

- A submodule arrives as a plain directory without its `.git`.

- A link arrives as a link, without its target.

- Files that pass through a clean filter here, such as git-lfs or git-crypt, go in as they lie on disk.
  The sandbox has no filter.

- The plugins take part.
  `push_clean` of every plugin runs, then every `push_post`.
  What they add goes in through them.

When the upload leaves a file out or changes one, oshbx names it, with the content it has here.

## Send a gitignored path

No push sends a gitignored path.
To send one, name it with `--with PATH` or `-w PATH`:

```sh
oshbx --with .env claude       # a session
oshbx push --with .env         # a push on its own
```

Repeat the option for more paths, each relative to where oshbx runs.
On a session, the option goes before the harness.
On a push, it goes right after `push`.
Anywhere else, as in `oshbx --with .env push`, oshbx prints the usage.

To send a path on every push of a repository, set `oshbx.with` in its git configuration:

```sh
git config --local --add oshbx.with .env
git config --local --unset oshbx.with PATH   # take one path out
git config --local --unset-all oshbx.with    # take them all out
```

Each path of `oshbx.with` starts from the top level of the repository.

The rules of such a path:

- The path lies inside the repository.
  A path of `.` would send every ignored path, so oshbx refuses it.

- A pattern in quotes goes in as a pattern.
  `oshbx push --with 'secrets/*.pem'` sends the `.pem` files of `secrets`, because `*` stays in its directory,
  as in a shell.
  `'secrets/**/*.pem'` reaches the directories below.

- A directory goes in by its name alone.
  The push stops for a pattern that matches a directory and nothing below it.

- The checkout in the sandbox ignores such a path that git ignores on the host.
  That keeps it out of `git status` there.

- A path that git doesn't ignore goes in as any push sends it.
  An edit that the agent makes to it comes back with a pull.

- A path missing from the host stops the push before any upload.
  The push stops the same way for a path outside the repository, or a pattern without a match.

- The path stays in the sandbox until oshbx replaces the sandbox.
  A later push that doesn't send it leaves it as it stands.

## A pull

`oshbx pull` brings the work of the sandbox back into your working tree.
Git makes the merge.
Yours comes from the working tree, theirs from the tree of the sandbox, and the base from the tree at the push.

- A file that the sandbox changed, and you didn't, comes back with the sandbox's version.
  A file that you changed, and the sandbox didn't, keeps your version.
  A file that you both changed, differently, comes back as a conflict.
  [Conflicts](conflicts.md) shows how to resolve it.

- Edits come back uncommitted, so you can read them before you commit.
  The pull never touches your index to read your working tree.

- The commits of the agent move your branch forward when they descend from the commit of the last push.
  The way must be clear too, without a merge or rebase of your own or a file both staged and modified.
  Otherwise oshbx keeps them under `refs/oshbx-sync/<sandbox>`, and the message says so.
  A fast-forward leaves what you had staged in the working tree, unstaged.

- The pull refuses a sandbox whose history left the pushed commit behind.
  That happens after a reset, a checkout, or an amended commit.
  `oshbx pull --force` merges its tree anyway, with the same protection.

- A submodule counts as its files.
  Edits below it come back into the working tree of the submodule on the host, uncommitted.

A pull never does any of the following:

- Undo work that has no commit here.

- Take over `.gitignore` or `.gitattributes`.
  The ones here decide.

- Write an ignored path, a rename onto an ignored name, or anything under `.git`.

- Write through a link.

- Write a path the merge doesn't name.

A pull that started the sandbox saves too what the plugins persist, as plain files on the machine,
after the pull of the tree.
See [Saved state](configuration.md#saved-state).

## A push, step by step

1. It pulls first when there was an earlier push.
   It refuses while conflicts of a pull remain unresolved.

2. It starts the sandbox, and sends it the commits it lacks, as a bundle.

3. It makes the checkout in the sandbox a copy of the branch, and deletes there the files deleted here.

4. It uploads the working tree as it stands, uncommitted edits included.
   It leaves gitignored files out, and doesn't send an empty checkout.
   A submodule arrives as a plain directory without its `.git`.

5. It runs `push_clean` of every plugin, then every `push_post`.
   What they add goes in through them.

6. It records the tree of the sandbox.
   That tree forms the base of the next pull.

## Limits

- A clean filter, such as git-lfs or git-crypt, runs on the host alone.
  An edit that the sandbox makes to a file behind one comes back as a conflict that keeps yours.
  A commit of such a file fast-forwards as it stands, so tell the agent not to commit such files.

- The repository needs a commit, and a shallow clone fails.
  A bundle can't hold cut history: run `git fetch --unshallow` first.

- Neither `$HOME` nor `/` works as the repository.

- With `core.autocrlf` on, oshbx refuses to run.
  It couldn't tell an edit from a conversion of line endings.

- No pull brings back a path that git ignores, whatever way it went in.
  What the agent edits of such a path stays in the sandbox.

- `oshbx pull` brings back neither a stash nor a branch the agent didn't merge.
  Either one keeps the sandbox from being replaced, rebuilt or pruned, and the message names it.
  `oshbx discard` doesn't save it, so deal with it in the sandbox first.

- A command waits for the sync lock of a repository for up to a minute, then gives up.

- The agent can move or delete the checkout in the sandbox, and an extra checkout.
  The next pull reports it as gone, and the next push puts the tree there again.

- A pull can't read a checkout in another object format than the repository here.
  It then pulls nothing and says so, and `oshbx discard` forgets the sandbox.
