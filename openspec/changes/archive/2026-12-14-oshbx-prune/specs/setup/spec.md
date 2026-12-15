## MODIFIED Requirements

### Requirement: Sandboxes of other tools are left alone

`oshbx setup`, `oshbx halt` and `oshbx prune` SHALL act only on sandboxes that carry the annotation of oshbx.

#### Scenario: A sandbox that is not ours

- **WHEN** a sandbox without the annotation of oshbx is Ready
- **THEN** `oshbx setup` does not ask it to confirm an update, `oshbx halt` does not stop it,
  and `oshbx prune` does not delete it
