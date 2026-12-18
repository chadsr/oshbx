# secret-service-linux

The credentials of the provider profiles, from the Secret Service of Linux.

- **Needs on the host** a Linux host that runs a Secret Service in a desktop session.
  It also needs `secret-tool` on PATH, the package `libsecret-tools` on Debian and Ubuntu.
  Each credential is an entry of service `openshell` and username `NAME`.
- **Needs in the sandbox** nothing.
  It has no layer, and it declares neither a volume nor a mount nor a network rule.
- **Declares** the `secret` hook.

## The secret hook

A credential is a variable a profile names in its `env_vars`.
When `oshbx setup` asks for one, it asks every agent and plugin that has a `secret` hook, in name order.
This plugin answers for each variable that the plugins before it didn't name:

```text
secret-tool lookup service openshell username NAME
```

`NAME` is the variable, the username of the entry, where `pass` has `openshell/NAME`.
A missing entry stops `oshbx setup` and names the command that adds it,
`secret-tool store --label="openshell NAME" service openshell username NAME`.
The same message covers a host where no Secret Service answers, as over SSH.
`secret-tool lookup` exits with 1 in both cases.
Where `secret-tool` isn't on PATH, the setup stops and names the package that has it.

The value goes to OpenShell, which keeps it and hands the agent a placeholder.
It never enters a sandbox.

A plugin of yours that provides a credential names it in its own `secret` hook and returns 1 for the others.
When its name sorts before `secret-service-linux`, oshbx asks it before this one.

## Set a credential

In a terminal of a desktop session, where a Secret Service answers, run the commands below.
For each credential, the first command adds the entry and the second shows it:

```sh
secret-tool store --label="openshell ZAI_CODING_PLAN_API_KEY" \
  service openshell username ZAI_CODING_PLAN_API_KEY
secret-tool lookup service openshell username ZAI_CODING_PLAN_API_KEY
secret-tool store --label="openshell ANTHROPIC_API_KEY" \
  service openshell username ANTHROPIC_API_KEY
secret-tool lookup service openshell username ANTHROPIC_API_KEY
```

`secret-tool store` reads the password from the terminal, once.
Run the command that adds an entry again to replace the key.
`secret-tool clear service openshell username NAME` removes the entry.
The page of each provider plugin gives its variable.

Link one plugin that gives credentials, since `pass` stops the setup on a credential it lacks.
