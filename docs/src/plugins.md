# Bundled plugins

An agent or a plugin is a directory under `~/.config/oshbx/agents/` or `~/.config/oshbx/plugins/`, or a link to one.
Each directory there counts as enabled.
Each bundled one has a page of its own:

| Kind | Name | What it adds | Key |
| --- | --- | --- | --- |
| Agent | [opencode](plugins/opencode.md) | The OpenCode agent | one of the keys of the providers below |
| Agent | [claude](plugins/claude.md) | The Claude Code agent | `ANTHROPIC_API_KEY` |
| Plugin | [docker](plugins/docker.md) | Builds the sandbox image and manages volumes with Docker | |
| Plugin | [podman](plugins/podman.md) | Builds the sandbox image and manages volumes with Podman | |
| Plugin | [mise](plugins/mise.md) | The tools of a repository, installed by mise | |
| Plugin | [openspec](plugins/openspec.md) | The OpenSpec store a repository declares | |
| Plugin | [pass](plugins/pass.md) | Provider credentials from `pass` | |
| Plugin | [keychain-macos](plugins/keychain-macos.md) | Provider credentials from the keychain of macOS | |
| Plugin | [secret-service-linux](plugins/secret-service-linux.md) | Provider credentials from the Secret Service of Linux | |
| Plugin | [github](plugins/github.md) | `gh` and `git` on GitHub as the user, with the token kept by OpenShell | `GH_TOKEN` |
| Plugin | [skills](plugins/skills.md) | The skills of `~/.agents/skills` | |
| Plugin | [anthropic](plugins/anthropic.md) | The profile of the Anthropic API | `ANTHROPIC_API_KEY` |
| Plugin | [zai-coding-plan](plugins/zai-coding-plan.md) | The profile of the Z.ai coding plan | `ZAI_CODING_PLAN_API_KEY` |
| Plugin | [openai](plugins/openai.md) | The profile of the OpenAI API | `OPENAI_API_KEY` |
| Plugin | [opencode-console](plugins/opencode-console.md) | The profile of the OpenCode Console | `OPENCODE_API_KEY` |
| Plugin | [ollama-cloud](plugins/ollama-cloud.md) | The profile of Ollama Cloud | `OLLAMA_API_KEY` |
| Plugin | [zai](plugins/zai.md) | The profile of the Z.ai API outside the coding plan | `ZAI_API_KEY` |

## Turn one on

`oshbx plugins enable NAME...` links a bundled agent or plugin into your configuration folder.
`oshbx plugins disable NAME...` removes that link alone.

Turn on the agent you want, a driver such as `docker` or `podman`, and the plugins that bring the keys your agent needs:

```sh
oshbx plugins enable claude docker pass anthropic
```

`oshbx plugins` lists every bundled agent and plugin with `on` or `off`.

To write your own, see [Writing a plugin](writing-a-plugin.md).
