# Spec Delta

## MODIFIED Requirements

### Requirement: The credentials in pass

The pass plugin SHALL give, in its `credential` hook, each credential of a profile:
the entry `openshell/NAME` of the password store, at `$PASSWORD_STORE_DIR` or `$HOME/.password-store`.
`oshbx setup` SHALL ask it when it's the default credential plugin.

#### Scenario: An entry for the pass plugin

- **WHEN** a profile gives a credential and the entry exists
- **THEN** its value comes from `pass show openshell/NAME`

#### Scenario: A missing entry

- **WHEN** the entry doesn't exist
- **THEN** the setup stops and names `pass insert openshell/NAME`

#### Scenario: pass can't show it

- **WHEN** `pass show` fails
- **THEN** the setup stops and says that `pass` can't show the entry

### Requirement: The credentials in the keychain

The keychain-macos plugin SHALL give, in its `credential` hook, each credential of a profile:
the generic password of service `openshell` and account `NAME` in the keychain of macOS.
Where `security` isn't on PATH, the hook SHALL return 1, which says that the plugin gives none.

#### Scenario: An entry for the keychain-macos plugin

- **WHEN** a profile gives a credential and the keychain has the entry
- **THEN** its value comes from `security find-generic-password -s openshell -a NAME -w`

#### Scenario: The tool is missing

- **WHEN** `security` isn't on PATH
- **THEN** the keychain-macos plugin returns 1, and the setup says to set another default

#### Scenario: A missing entry

- **WHEN** the keychain doesn't have the entry
- **THEN** the setup stops and names `security add-generic-password -U -s openshell -a NAME -w`

#### Scenario: The keychain can't show it

- **WHEN** `security` fails for another reason, as when the user denies access to the keychain
- **THEN** the setup stops and says that the keychain can't show the entry

### Requirement: The credentials in the Secret Service

The secret-service-linux plugin SHALL give, in its `credential` hook, each credential of a profile:
the secret with the attributes `service=openshell` and `username=NAME` in the Secret Service.
Where `secret-tool` isn't on PATH, the setup SHALL stop and say which package has the tool.

#### Scenario: An entry for the secret-service-linux plugin

- **WHEN** a profile gives a credential and the Secret Service has the entry
- **THEN** its value comes from `secret-tool lookup service openshell username NAME`

#### Scenario: The tool is missing

- **WHEN** `secret-tool` isn't on PATH
- **THEN** the setup stops and says which package has `secret-tool`

#### Scenario: No entry, or no Secret Service

- **WHEN** `secret-tool lookup` doesn't give a secret, as on a host without a desktop session
- **THEN** the setup stops and names `secret-tool store --label="openshell NAME" service openshell username NAME`
