# Spec Delta

## MODIFIED Requirements

### Requirement: The commits of the sandbox fast-forward the branch

The commits of the sandbox SHALL fast-forward the branch of the host when they descend from the host's commit at launch.
The host SHALL be on the same branch, at that commit or at the commit of the sandbox.
The host SHALL be free of a merge, a rebase, a cherry-pick or a revert in progress.
A file that is both staged and modified SHALL not exist on the host.

#### Scenario: A commit on the branch

- **WHEN** the agent committed on the branch it started from
- **THEN** the branch of the host is fast-forwarded to that commit

#### Scenario: The host made its own commit

- **WHEN** the branch of the host moved since the push
- **THEN** the branch isn't fast-forwarded, and the changes arrive uncommitted

#### Scenario: A rebase in progress on the host

- **WHEN** the host is in a rebase of its own that stopped and the sandbox committed
- **THEN** no reset moves the `HEAD` of the rebase, and the commits of the sandbox wait under the ref

### Requirement: Commits that can't fast-forward wait on a ref

Commits that can't fast-forward the branch SHALL wait under `refs/oshbx-sync/<sandbox>`,
with the commit as a suffix when that ref already contains other commits.
Their changes SHALL still come back as uncommitted edits. oshbx SHALL name the ref for a `git merge`
and say to commit the applied changes first.

#### Scenario: A merge in progress on the host

- **WHEN** the host is in a merge of its own and the sandbox committed
- **THEN** no reset ends the merge of the host, and the commits of the sandbox wait under the ref

#### Scenario: A commit on another branch

- **WHEN** the agent committed on a branch it switched to
- **THEN** the branch of the host keeps its commit, and the commits of the sandbox wait under the ref

#### Scenario: The hint before the merge

- **WHEN** the commits of the sandbox wait under the ref and their changes came back uncommitted
- **THEN** the message gives the ref and says to commit the applied changes before the `git merge`
