# Design

## Context

See proposal.md, Why.
`oshbx` sources seven libraries before it reads its first argument, and defines `usage()` after them.
Only `.github/workflows/ci.yml` and `.github/workflows/release.yml` call `packaging/build.sh`.
The archived change `oshbx-completions` rejected a command that prints a script,
because oshbx would load its libraries for a shell at each start.

## Goals / Non-Goals

**Goals:**

- A shell loads a completion script without knowing where the tree is.

**Non-Goals:**

- A check of an installed package in CI beyond `oshbx --version`.
- zsh and fish in CI.

## Decisions

### 1. `oshbx completion` prints a file before the libraries are loaded

A shell rc runs the command at each start, as `source <(oshbx completion bash)`.
Loading the libraries costs about 6 ms, against 1 ms for a bash that does nothing else.
The branch stands right after `OSHBX_ROOT` is set, and `usage()` moves above the `source` lines,
because the branch prints the usage for a missing or an unknown shell.
This answers the objection of `oshbx-completions`.
*Alternative: a case in the dispatch at the end of `oshbx`.*
Every shell start would pay the libraries.

### 2. `completion` is the last command

It ends `COMMANDS`, the usage line and the command list of each completion script.
The test of consecutive pairs covers it, and `plugin.sh` refuses an agent of that name.
Each script offers `bash zsh fish` after `completion`, in one line.

### 3. `packaging/stage.sh` stages and does nothing else

The script keeps the two guards of the tag, `git archive`, and the `version` and `epoch` it writes for the workflows.
It takes no argument. nFPM builds the packages.

### 4. CI runs what it installed

Each install step ends with `oshbx --version`.
The guards of the tag tie that line to the tag already.
The checks of the links go, since they restated the symlinks of `packaging/nfpm.yaml`.
The driving of the shells goes with them, since the completion scripts have their tests.
The package keeps its links to the folders that bash-completion, zsh and fish search by default.

### 5. The README keeps the `fpath` line for zsh

bash and fish load the script through the command, as the READMEs of `gh` and `kubectl` show.
`_oshbx` is an autoload file, which zsh loads from a folder of `fpath`,
and a tarball or a checkout is at a folder the README names.

## Risks / Trade-offs

- [A link of a package leads elsewhere] → The links change rarely.
  The first release is installed once by hand, in the three shells.
- [The command starts bash at each shell] → The branch runs before the libraries,
  after the check of the bash version alone.
