# Conflicts

A file that you and the sandbox changed, differently, comes back from a pull as a conflict.
The stages of the conflict go into the index, so `git status` shows them.

## Resolve a conflict

Keep your version, or take the one of the sandbox:

```sh
git checkout --ours -- <file> && git reset -q -- <file>    # keep yours
git checkout --theirs -- <file> && git add -- <file>       # take the sandbox's
```

| The conflict | The fix |
| --- | --- |
| You edited the file, and the sandbox deleted it | Keep yours: `git rm -- <file>` |
| You deleted the file, and the sandbox edited it | Take the sandbox's: `git rm -- <file>` |
| A file inside a submodule | Edit the file, or run `git show <ref>:<file> > <file>` for a side |
| A conflict that couldn't go into the index | Edit the file, or take a side as [below](#conflicts-outside-the-index) |

The message of a pull prints the commands that apply to its conflicts, each with its paths.

## A pull that stops

Until you resolve every conflict, oshbx refuses to pull, push, or start.
`oshbx stop` alone goes ahead.
It pulls nothing while conflicts remain, and it says so before it stops the sandbox.

A pull that stops leaves the work in the sandbox.
The next `oshbx pull` finishes an interrupted pull, and offers the work again.

## Conflicts outside the index

A conflict that couldn't go into the index appears as not in the index.
Its file keeps the content oshbx wrote.
Take a side from one of the refs below, or edit the file:

```sh
git restore --source=<ref> --worktree -- <file>
```

That happens during a merge of your own, when the index has a staged version that the conflict would replace.
It happens too when the file lies inside a submodule at any depth.

A file that keeps the version of the host behaves differently.
That goes for `.gitignore`, `.gitattributes`, or an edit of yours that the sandbox undid.
When one of them couldn't go into the index, you have nothing to resolve, and it doesn't block anything.

## The refs that keep every version

Each pull leaves versions of the tree in the repository on the host, so that you can find every version again.

| Ref | What it holds |
| --- | --- |
| `refs/oshbx-sync/<sandbox>.host` | Yours, as before the pull |
| `refs/oshbx-sync/<sandbox>.sandbox` | The tree of the sandbox |
| `refs/oshbx-sync/<sandbox>.merged` | What the merge meant to write |
| `refs/oshbx-sync/<sandbox>` | Commits that couldn't move the branch |
| `refs/oshbx-sync/<sandbox>-<commit>` | Commits of a later pull, while the plain ref keeps the earlier ones |
| `refs/oshbx-sync/<sandbox>.discarded-<stamp>` | What `oshbx discard` kept |
