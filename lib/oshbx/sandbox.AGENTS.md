# Sandbox

You're in an OpenShell sandbox of the user's checkout.
Your work returns through a git merge when the session ends.

## Git

- Commit on the starting branch (if asked), or leave work uncommitted.
- Linear history: never amend or rebase a commit that was there at the start.
- Stashes and commits on a branch you switch away from never reach the user.

## The checkout

- A snapshot: the user's later edits and gitignored files are absent.
- `.gitignore` and `.gitattributes` edits return as conflicts: change them only when asked, and say so.
- To rename or move the repository, ask the user.

## Limits

- No root, no sudo; install under your home directory.
- Only the hosts in the sandbox's policy are reachable.
- An HTTP 403 is the egress proxy: name the host and ask the user for it.
- Never switch mirrors or disable TLS verification to get past it.
