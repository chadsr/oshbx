# Spec Delta

## MODIFIED Requirements

### Requirement: Name of a sandbox

oshbx SHALL name a repository's sandbox
`<the first 12 characters of the name of its directory>-<the first 6 hex digits of the hash of its path>`: 19 characters
at most, without a prefix.
The directory counts in lower case, and a run of characters that aren't a letter or a digit is one `-`,
a dash the directory itself has included, and without a `-` at either end.
The hash is of the top level of the repository. oshbx SHALL NOT prefix the names of its sandboxes or their files.

#### Scenario: A long directory name

- **WHEN** a repository's directory has a long name
- **THEN** oshbx names its sandbox with 19 characters, and the checkout inside the sandbox has the whole name

#### Scenario: A short directory name

- **WHEN** a repository's directory has the name `App`, and the hash of its path starts with `1a2b3c`
- **THEN** oshbx names its sandbox `app-1a2b3c`

#### Scenario: A name with other characters

- **WHEN** a repository's directory has the name `My_Project (2)`
- **THEN** the sandbox's name starts with `my-project-2-`

#### Scenario: A dash next to other characters

- **WHEN** a repository's directory has the name `a-_b`
- **THEN** the sandbox's name starts with `a-b-`

#### Scenario: A cut at a dash

- **WHEN** a repository's directory has the name `abc-def-ghi-jkl`
- **THEN** the sandbox's name starts with `abc-def-ghi-`

#### Scenario: A name without a letter or a digit

- **WHEN** the name of a repository's directory has no letter and no digit
- **THEN** the sandbox's name starts with `repo-`

## ADDED Requirements

### Requirement: A name two repositories share

The name of a sandbox can be the name another repository would get.
That happens when the first 12 characters of the names of their directories are the same,
and when the first 6 hex digits of the hashes of their paths are too.
The state file of a name records the directory of its repository.
When oshbx computes a name whose state file records another directory, oshbx SHALL stop before it touches a sandbox,
and SHALL give the two directories.

#### Scenario: Another repository has the name

- **WHEN** oshbx runs in a repository whose name is that of a state file that records another directory
- **THEN** oshbx stops, gives that directory and this one, and doesn't push

#### Scenario: The state file records this repository

- **WHEN** oshbx runs in a repository whose state file records its directory
- **THEN** oshbx goes on as usual
