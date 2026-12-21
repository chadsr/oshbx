# Spec Delta

## REMOVED Requirements

### Requirement: The user of the image

**Reason**: oshbx read the user of the final image to make it the owner of a persisted volume.
The volumes it makes now are the ones a plugin mounts, and those keep the owner they have.
**Migration**: None.
A base may set `USER` to a name.
