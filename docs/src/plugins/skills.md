# `skills` plugin

The skills of the host, `$HOME/.agents/skills`, for what runs in the sandbox.

- **Needs on the host** `$HOME/.agents/skills`, a directory of skills.
  Without it every push warns that the sandbox runs without skills.
- **Needs in the sandbox** nothing.
  It has no layer, and it declares neither a volume nor a mount nor a network rule.
- **Declares** the `push_clean` and `push_post` hooks.

After each push, `push_post` puts a copy of `$HOME/.agents/skills` at `/sandbox/.agents/skills`,
where the agents look for skills.
When the directory is a link, oshbx copies what it points to,
and it arrives as `skills` whatever the name of the target.

Before that, `push_clean` removes `/sandbox/.agents/skills`.
What an agent planted there, in place of the skills of the host, must not load at the next session.
