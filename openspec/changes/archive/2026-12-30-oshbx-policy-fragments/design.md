# Design

## Context

See proposal.md - Why.
Facts behind the approach:

- oshbx is one bash process on macOS or Linux, and the host lacks a YAML parser.
  `portability` lets macOS take nothing from Homebrew but `bash`, `flock` and `jq`.
  The tests run on a busybox host as well.
  Decision 11 of the archived `oshbx-plugin-model` design refused `yq` for its name clash,
  and this change doesn't add a reader either.
- `openshell policy lint`, checked on CLI 0.1.14 (the notes of v0.1.15 don't mention a change to it):
  - it takes one file a call, and its errors are prose: there is no output as JSON, and oshbx parses none of it;
  - a call is about 32 ms here (10 calls in 0.32 s);
  - `version: 1`, `network_policies:` and one indented fragment make a valid policy:
    the wrapper `hk.pkl:69` lints the bundled fragments with;
  - an unknown field is reported by its path alone, with no line; a duplicate key and a parse error carry a line;
  - `network_policies:` alone fails as `null is not an object`;
  - a fragment at four spaces, alone, is valid: the lint cannot see the old form.
- `assemble_policy` (`lib/oshbx/lifecycle.sh:396-437`) runs at each start and writes `$WORK/policy.yaml`,
  which the EXIT trap removes.
  `diagnose` (`lib/oshbx/diagnose.sh`) never calls it.
- The bundled fragments number seven, and their keys are `[a-z0-9_-]`.
  `description` is no field of the schema, so no entry has a block scalar.

## Goals / Non-Goals

**Goals:**

- A fragment is a YAML document, which a formatter and a linter may touch.
- Every stop gives a file the user wrote.
- No new dependency.

**Non-Goals:**

- Reading YAML in bash.
- Merging entries, or replacing one by a drop-in.
- Line numbers of the lint that count from the fragment: they count from the wrapper, which is two higher.

## Decisions

### 1. A mapping at column 0, checked as text

`fragment_check` walks a fragment line by line.
A blank line or a comment passes.
An indented line before the first key is the old form,
since every line inside an entry follows its key. oshbx stops with the file, the line and the remedy:
take the two leading spaces off each line.
Every other line at column 0 must match `^[a-z0-9_-]+:`.
Anything else there stops oshbx too, with the file, the line and the remedy: each entry starts at column 0,
as `mine_api:`.
Everything else in a fragment is inside an entry, and indented.

```text
mine_api:              a fragment: a mapping at column 0
  name: API
  endpoints:
    - host: example.com

  mine_api:            the old form: two spaces in        --> stop, file and line, take them off
- path: /bin           a list pasted at column 0          --> stop, file and line
network_middlewares:   caught before, by its grep         --> stop, file, take its line out
```

The text checks are sound for that form:

- The duplicate scan reads the keys with the same regex at the same column, so it sees every key of every fragment.
- Every key inside an entry is indented by that entry, and it starts at column 2 or more.
- The splice `sed 's/^./  &/'` gives two spaces to each non-empty line.
  A blank line remains blank in the assembled file.

*Why not:* a fragment as a whole policy with a `network_policies:` of its own
(oshbx would cut YAML by text to get the entries out).
JSON fragments, read by `jq`: `jq` doesn't write YAML, the base remains YAML, and a user would write JSON.
A reader in bash (decision 11).

### 2. `openshell policy lint` is the parser: once per fragment, once for the whole

In the loop that checks each fragment, after the duplicate scan:

```bash
{ printf 'version: 1\nnetwork_policies:\n'; sed 's/^./  &/' "$f"; } >"$WORK/fragment.yaml"
osx policy lint "$WORK/fragment.yaml" ||
  die "${f} does not pass 'openshell policy lint'"
```

The wrapper is the one of `hk.pkl`, which takes the same `sed`.
The lint of the assembled policy stays after `policy_read_only`, as the last gate:
it judges the base and the edit of `read_only`, which no fragment alone holds.

| Check | Catches | Gives |
|---|---|---|
| `fragment_check` | the old form; a line at column 0 that is no key | the file and the line |
| The grep for middlewares | `network_middlewares:` | the file |
| The duplicate scan | a key in two fragments | both files |
| The lint of a fragment | a field the schema doesn't know, a wrong type, a tab in an entry | the file |
| The lint of the assembly | the base; `read_only` after the edit | the assembled policy |

*Why at each start, and not only after the assembled lint fails:* one code path results,
and every fragment is judged every time.
The other way needs a second code path.
The tests couldn't exercise it with the mock, which fails every lint when told to fail.
Each fragment adds one call, about 32 ms here.
The bundled seven take 0.25 s, next to a start that takes seconds.
If a slow host shows the cost, the other way remains: lint a fragment only after the assembled lint fails.

*Why not:* mapping the lines of a lint error back to fragments: most errors have no line,
and oshbx would depend on the prose.
An optional `yq` where one is installed (two programs with two behaviours: the problem this change answers).

### 3. `diagnose` runs the assembly in a subshell

This block goes before the call of `run_hook diagnose`:

```bash
work_dir
if out="$(assemble_policy 2>&1)"; then
  echo "ok    sandbox policy"
else
  printf 'FAIL  sandbox policy\n%s\n' "$out"
  DIAG_FAILED=1
fi
```

`work_dir` runs in the parent.
The EXIT trap then removes the directory.
`resolve_base` runs in the subshell too, because only the path of a session sets `BASE_DIR`.
`assemble_policy` runs in the subshell, so its `die` doesn't stop `diagnose`, which keeps reporting
(`It goes on after a failure`).
`policy_read_only` works there: `OSHBX_MOUNTS` is filled at plugin load (`lib/oshbx/plugin.sh:638-651`).
The `die` of the assembled lint no longer names `${SANDBOX_NAME}`, which `diagnose` doesn't have.

### 4. The bundled fragments and the repository

The seven `plugins/*/network.yaml` lose two leading spaces on each line, then take yamlfmt.
`hk.pkl` drops the yamlfmt exclude, and its wrapper indents the fragment it lints.
A repository of a user formats `**/network.yaml` and `**/*.d/*.yaml` the same way, with no exclude.

### 5. No migration code

A fragment indented by two stops oshbx, and the message gives the remedy. oshbx doesn't migrate,
because a migration would read the indentation this change stops trusting.

## Risks / Trade-offs

- [One lint call more per fragment, at each start] → about 32 ms each here.
  Decision 2 describes the other way as the fallback.
- [The lines in the error of a fragment's lint count from the wrapper] → the stop gives the file.
  The path of an unknown field points to the entry.
- [A formatter writes what `fragment_check` refuses,
  such as a `---` marker or a quoted key] → the stop gives the file and the line. yamlfmt doesn't produce either.
- [An empty fragment] → its wrapper fails as `network_policies: null is not an object`, and the stop gives the file,
  without a special case.
- [A key twice in one file] → the duplicate scan says `in two network fragments: F and F`.
  That is true, and it stays.
- [The prose of the lint changes between versions of OpenShell] → oshbx prints it and gives the file.
  It parses none of it.

## Migration Plan

1. One PR, or two.
   The first brings the form with its tests, and the second brings `diagnose`.
   The code and the bundled fragments move together, since each is wrong without the other.
2. Release note, in the GitHub release
   (the repository has no changelog):
   "Fragments are written at column 0 since <version>. oshbx stops on an indented fragment and names it:
   take the two leading spaces off each line."
3. Rollback: a revert before the release.
   After it, the old code fails at the lint on a fragment a user wrote at column 0,
   because its keys land beside `network_policies:`.
   The note has to say so.
