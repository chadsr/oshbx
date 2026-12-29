# Spec Delta

## ADDED Requirements

### Requirement: The origin goes along

After each push, each checkout in the sandbox SHALL have the `origin` of its repository on the host.
Its URL is the same, without the user and the password that are in it.
Where the host has none, the checkout SHALL have none.
What an agent made of `origin` before SHALL not remain.

#### Scenario: The host has an origin

- **WHEN** the repository on the host has an `origin` and an agent changed `origin` of the checkout in the sandbox
- **THEN** after a push, `origin` of the checkout is the URL of the host

#### Scenario: The host has none

- **WHEN** the repository on the host has no `origin` and an agent added one to the checkout in the sandbox
- **THEN** after a push, the checkout in the sandbox doesn't have one

#### Scenario: A password in the URL

- **WHEN** the URL of `origin` on the host has a user and a password
- **THEN** the checkout in the sandbox gets the URL without them
