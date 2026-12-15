# Sandbox

You're in an OpenShell sandbox of the user's checkout.
Your work returns through a git merge when the session ends.

## Git

- Commit on the starting branch (if asked), or leave work uncommitted.
- Linear history: never amend or rebase a commit that was there at the start.
- Stashes and commits on a branch you switch away from never reach the user.

## The checkout

- It is a snapshot, without the user's later edits and gitignored files.
- `.gitignore` and `.gitattributes` edits return as conflicts: change them when the task asks for it, and say so.
- To rename or move the repository, ask the user.

## Limits

- You have neither root nor sudo.
  Install what you need under your home directory.
- The hosts in the sandbox's policy are reachable, and the rest are not.
- An HTTP 403 comes from the egress proxy.
  Report the host to the user and ask for it to be allowed.
- Never switch mirrors or turn off TLS verification to get past it.
