# skills

The skills of the host, `$HOME/.agents/skills`, for what runs in the sandbox.

- **Needs on the host:** `$HOME/.agents/skills`, a directory of skills.
  Without it every push warns that the sandbox runs without skills.
- **Needs in the sandbox:** nothing. It brings no layer, and declares no
  volume, no mount and no network rule.
- **Declares:** the `push_clean` and `push_post` hooks.

After each push, `push_post` puts a copy of `$HOME/.agents/skills` at
`/sandbox/.agents/skills`, where the agents look for skills. When the
directory is a link, what it points to is copied, and it arrives as `skills`
whatever the target is called.

Before that, `push_clean` removes `/sandbox/.agents/skills`: what an agent
planted in place of the host's skills must not load at the next session.
