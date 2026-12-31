# Spec Delta

## MODIFIED Requirements

### Requirement: Contents of a base

A base SHALL contain what oshbx, OpenShell and agents need and nothing more.
That is `bash`, `git`, `ca-certificates`, the GNU `coreutils`, `findutils`, `grep`, `sed`,
`gawk` and `diffutils` in place of the BusyBox applets, and `make`, `curl`, `jq`, `ripgrep` and `zstd`.
The rest is a passwd entry for uid 1000 whose shell is `/bin/bash`, and a numeric `USER`.
The environment of a base has `HOME=/sandbox` and `DO_NOT_TRACK=1`.
`/sandbox` has the skeleton, and `/etc/profile.d/oshbx.sh` is there.

#### Scenario: A new sandbox

- **WHEN** a command runs in a sandbox made from a base alone
- **THEN** `bash` and `git` have no network access, `$HOME` is `/sandbox`, `DO_NOT_TRACK` is `1`,
  `/sandbox` has `.config`, `.cache`, `.local/share` and `.local/state`, `zstd` is on the `PATH`,
  and `git` knows both object formats of git, SHA-1 and SHA-256

#### Scenario: A command of an agent

- **WHEN** a command runs in a sandbox made from a base alone
- **THEN** `grep -P`, `date -d yesterday` and `sed -n '0,/x/p'` give the answer of GNU and not of BusyBox,
  an `awk` with an array in an array runs, and `make`, `curl`, `jq` and the `rg` of `ripgrep` are on the `PATH`
