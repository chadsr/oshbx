# This checkout is a sandbox

You work in a sandbox that oshbx made from a snapshot of the user's checkout.
The user is on their own machine, with the same repository. Your work reaches
them in one way: when your session ends, oshbx merges this checkout back into
theirs.

## How work returns

Your work returns through a git merge.

- Commit on the branch you started from, or leave your edits uncommitted.
  Both come back.
- Stay on that branch, and do not amend or rebase a commit that was there when
  you started. A stash stays in this sandbox, and so do the commits of a branch
  you switch away from: the user never sees them.

## What this checkout is

- It is a snapshot. Edits the user makes now are not here until a later session
  starts, and gitignored files are not here at all: they stayed on the user's
  machine.
- A change to `.gitignore` or `.gitattributes` comes back as a conflict in the
  user's checkout, because those files decide what oshbx carries. Change them
  only when the task asks for it, and say so.
- This directory, and every other directory oshbx syncs into, stays where it
  is: each is a mount point, which cannot be moved, renamed or removed. To
  rename or move the repository, ask the user to do it on their machine.

## What you cannot do

- There is no root and no sudo. Install what you need into user space, under
  your home directory.
- Only the hosts in the sandbox's policy are reachable. An HTTP 403 is the
  egress proxy refusing a host: name the host and ask the user for it. Do not
  try other mirrors, and never disable TLS verification to get past it.
- API keys are placeholders in this sandbox: never print them, and never ask
  the user for a real one.
