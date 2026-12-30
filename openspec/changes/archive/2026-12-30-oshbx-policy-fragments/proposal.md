# Proposal

## Why

A network fragment is "entries two spaces in": a file that is no YAML document on its own.
A formatter strips the indent, and the keys land beside `network_policies:`.
The repository keeps yamlfmt off its own fragments (`hk.pkl:128-130`).
A user's `*.d/*.yaml` has no stable name, and each user then needs a per-directory exclude.
A user's setup showed the cost: the drop-ins could not be linted at all.

oshbx checks the form with indentation, not YAML.
The duplicate check is `^  key:`, which misses a key at another indent.
The middleware check greps for a line at column 0 that the documented form cannot produce.
The lint of the assembled policy is the first read of a fragment, before a sandbox is made.
When that lint fails, it points to a line of an assembled file.
The user never wrote that file and cannot open it, since the scratch folder is gone by then.
A fragment at four spaces passes the lint as valid.

OpenShell v0.1.15 composes a policy from one file and doesn't merge.
No YAML tool is on every host oshbx supports: `yq` is two programs under one name, and python,
ruby and perl bring no parser.
The one YAML parser every host has is `openshell policy lint`.
Today it reads the fragments once, glued together.

## What Changes

- **BREAKING: a fragment is a mapping at column 0.**
  Every `plugins/<name>/network.yaml`,
  `plugins/<name>.d/*.yaml` and `bases/<base>.d/*.yaml` puts its entries at column 0,
  and oshbx indents them under `network_policies:` when it assembles the policy.
  An indented fragment stops oshbx, with the file, the line and the remedy: take the two leading spaces off each line.
  A line at column 0 that is no entry key stops oshbx too.
  The bundled fragments move to the new form in this change.
- **Each fragment is linted alone.**
  Before the assembled policy, oshbx wraps every fragment as a policy and runs `openshell policy lint` on it,
  as `hk.pkl` does for the bundled ones.
  A fragment that fails stops oshbx, with its file.
  The assembled policy is still linted before anything is built.
- **`diagnose` checks the sandbox policy.**
  It assembles and lints the policy as a session does.
  It prints `ok    sandbox policy` or the failure with its file, then goes on to the other checks.
- **The repository formats and lints its fragments as any YAML.**
  The yamlfmt exclude goes, and the hk wrapper indents.
- Non-goals: a YAML reader on the host.
  Merging entries, or replacing one by a drop-in, remains out of this change.
  `policy_read_only` and `profile_optional` remain as they are: they edit and read what oshbx provides.
  Anything in OpenShell.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `sandbox-policy`: `Form of a network fragment` says the entries are at column 0, and gets the two stops:
  an indented fragment, and a line at column 0 that is no key.
  `Linted before creation` lints each fragment alone and gives the one that fails.
- `diagnose`: a new requirement, `The sandbox policy`: `diagnose` assembles and lints the policy as a session does.
  It reports the result in one line and goes on after a failure.

## Impact

- **Code:** `lib/oshbx/lifecycle.sh`, in `assemble_policy`: `fragment_check`, the key regex at column 0,
  the indented splice, and the lint of each fragment.
  `lib/oshbx/diagnose.sh`: one block before the `diagnose` hooks.
  About 27 lines of bash.
- **Bundled fragments:** the seven `plugins/*/network.yaml` lose their two spaces, then yamlfmt.
- **Tests:** `tests/sandbox-policy.bats`, `tests/diagnose.bats`, two fixtures of `tests/plugin-api.bats`,
  and the assertions on the form of a fragment in `tests/bundled-plugins.bats` and `tests/bundled-harnesses.bats`.
  The assertions on the assembled policy, in `tests/plugin-api.bats`,
  `tests/sandbox-policy.bats` and `tests/bundled-harnesses.bats`, stay as they are.
  `tests/sandbox-image.bats` is untouched.
- **Lint:** `hk.pkl`: the `yamlfmt` exclude goes, and the `openshell-policy` wrapper indents the fragment it wraps.
- **Docs:** `docs/src/writing-a-plugin.md`, `docs/src/plugins/docker-mcp.md`, `plugins/docker-mcp/README.md`,
  `skills/oshbx-plugin/SKILL.md` and `skills/oshbx-config/SKILL.md`.
- **Dependencies:** none.
  `openshell policy lint` remains the parser, once more per fragment: about 32 ms each, seven bundled fragments.
- **Compatibility:** every drop-in written before this is indented by two,
  and it stops oshbx with its remedy in the message. oshbx doesn't migrate: one form, one remedy.
  A sandbox is replaced at its next start only if the assembled policy changes, as for any changed rule.
- **Order:** one PR, or two.
  The first brings the form with its tests, and the second brings `diagnose`.
