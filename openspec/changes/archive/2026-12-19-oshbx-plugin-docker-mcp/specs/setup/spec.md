# Spec Delta

## MODIFIED Requirements

### Requirement: The credential hook

For each credential a profile's `env_vars` names,
oshbx SHALL ask the `credential` hook of the default credential plugin alone.
Exit 0 prints the value, 1 means “this plugin” after the hook printed the remedy.
Any other status stops the setup.
The value is one line that isn't empty.
A credential with `required: false` is the exception.
When the hook gives none, `oshbx setup` SHALL go on.
It SHALL give the provider a value in its place, and say that the credential is optional.

#### Scenario: The default plugin gives the credential

- **WHEN** the credential plugins `pass` and `keychain-macos` are on, `credential=pass`, and a profile has a credential
- **THEN** the value comes from `pass`, and `keychain-macos` isn't asked

#### Scenario: No plugin gives it

- **WHEN** the `credential` hook of the default plugin exits with 1
- **THEN** the setup stops and gives the credential, the profile and the plugin, and says to set another default

#### Scenario: A hook stops on it

- **WHEN** the `credential` hook of the default plugin exits with 3
- **THEN** the setup stops and names the plugin and the credential

#### Scenario: A hook gives an empty value or more than one line

- **WHEN** the `credential` hook of the default plugin exits with 0 and gives an empty value,
  or one with more than one line
- **THEN** the setup stops and names the plugin and the credential

#### Scenario: An optional credential without a value

- **WHEN** a profile has a credential with `required: false`
  and the `credential` hook of the default plugin stops without a value
- **THEN** the setup goes on and the provider gets that credential with a value that isn't empty
- **AND** the output says that the credential is optional

#### Scenario: An optional credential with a value

- **WHEN** the hook gives the value of a credential with `required: false`
- **THEN** the provider gets that value, as for any credential
