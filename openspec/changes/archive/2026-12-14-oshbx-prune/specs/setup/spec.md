## MODIFIED Requirements

### Requirement: Leaving the sandboxes of other tools alone

`oshbx setup`, `oshbx halt` and `oshbx prune` SHALL act on sandboxes that have the annotation of oshbx and on no others.

#### Scenario: A sandbox that belongs to another tool

- **WHEN** a sandbox without the annotation of oshbx is Ready
- **THEN** `oshbx setup` doesn't ask it to confirm an update, `oshbx halt` doesn't stop it,
  and `oshbx prune` doesn't delete it
