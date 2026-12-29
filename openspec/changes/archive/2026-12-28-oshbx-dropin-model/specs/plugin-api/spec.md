# Spec Delta

## MODIFIED Requirements

### Requirement: A drop-in directory

The `plugins/` of the configuration folder MAY hold `<name>.d/`, the drop-in directory of the plugin `<name>`.
It MAY hold `*.conf`, `*.sh` and `*.yaml` files, a `*.plugin.sh` file, an `image/` directory and a `profile.yaml`.
Those apply to that plugin in effect, after its own files.
A `*.yaml` has network rules, as `sandbox-policy` says.
`profile.yaml` is a profile, as `A profile drop-in` says.
`*.plugin.sh` defines hooks of the host, as `A host drop-in` says.
`image/` is a layer, as `sandbox-image` says.
A name that starts with `.` or `#`, or ends with `~`, is nothing.
Anything else SHALL stop oshbx, naming the plugin, the directory and the file.
A directory other than `image` SHALL stop oshbx the same way.
A drop-in directory SHALL turn nothing on, and do nothing for a plugin that is off.

#### Scenario: A file that is no drop-in

- **WHEN** the drop-in directory of `docker-mcp` holds `README.md`
- **THEN** oshbx stops before anything runs, names the file and says that a drop-in ends in `.conf`, `.sh` or `.yaml`

#### Scenario: A plugin that is off

- **WHEN** the drop-in directory of `mise` holds a drop-in and `mise` is off
- **THEN** nothing of it is read, oshbx warns nothing,
  and `oshbx plugins` doesn't give a line to a plugin for the directory

#### Scenario: A name that starts with a dot

- **WHEN** the drop-in directory of `mise` holds `.DS_Store`, `#20-mine.conf`, `20-mine.conf~` and a drop-in
- **THEN** oshbx goes on as if the first three files weren't there

#### Scenario: A directory in it

- **WHEN** the drop-in directory of `mise` holds a directory `image` with a `Dockerfile`
- **THEN** oshbx builds it as a layer right after the layer of `mise`, and doesn't stop

#### Scenario: Another directory in it

- **WHEN** the drop-in directory of `mise` holds a directory `layers`
- **THEN** oshbx stops before anything runs and names it

### Requirement: A drop-in can't take away what runs

`clean`, `after_push` and `check_image` alone on a line SHALL stop oshbx.
The stop gives the plugin, the drop-in and the line, and says to write the line to run instead.
Only a plugin that replaces it whole changes what a plugin runs.
`persist`, `cache`, `mount`, `copy`, `credential`, `instruct` and `diagnose` may be reset.

#### Scenario: A key that runs something

- **WHEN** the drop-in directory of `claude` holds `10-no-clean.conf` with the line `clean` alone
- **THEN** oshbx stops and names the plugin, the drop-in, and says to write the `clean` line to run instead

### Requirement: The keys of the conf

The keys SHALL be `description TEXT...`, `harness CMD [ARG...]`, `driver NAME`, `persist DIR`, `cache DIR`,
`mount VOLUME DIR [ro]`, `copy HOSTDIR SANDBOXDIR [ENTRY...]`, `credential VAR PATH`, `clean FN`,
`after_push FN [ARG...]`, `check_image CMD`, `instruct TEXT...` and `diagnose URL [TEXT...]`.
`description`, `harness` and `driver` SHALL be there once at most.
The other keys may repeat.

#### Scenario: A line that is there twice

- **WHEN** a conf holds two `driver` lines
- **THEN** oshbx stops and prints the two lines

### Requirement: A path of the conf

A path of `persist`, `cache`, `copy`, `credential` and `mount` SHALL be absolute and canonical after the expansion:
every segment of it is a name other than `.` or `..`.
None of them is empty.
The path ends without a slash.
An `ENTRY` of `copy` SHALL be a name alone: no slash, `.` or `..`.
Another form SHALL stop oshbx before anything runs, which prints the line.

#### Scenario: A parent directory

- **WHEN** a conf holds `persist /sandbox/../etc`
- **THEN** oshbx stops before anything runs and prints the line

#### Scenario: An entry that climbs

- **WHEN** a conf holds `copy ~/.config/mine /sandbox/mine ../../.ssh`
- **THEN** oshbx stops before anything runs and prints the line

## ADDED Requirements

### Requirement: A host drop-in

A `*.plugin.sh` of a drop-in directory SHALL follow the rule of `plugin.sh`:
bash that defines the hooks of the plugin and does nothing else. oshbx SHALL source it
after the `plugin.sh` of the plugin, in name order, where it sources that file.
A hook it defines again SHALL replace the one before.
It SHALL check each with `bash -n` while the plugins load.

#### Scenario: A hook added

- **WHEN** the drop-in directory of `docker-mcp` holds `30-token.plugin.sh`, which defines `docker_mcp_session_pre`
- **THEN** that hook runs before every session, after the hooks of the same name that came before it

#### Scenario: A drop-in that doesn't parse

- **WHEN** the drop-in directory of `docker-mcp` holds `30-token.plugin.sh` with a syntax error
- **THEN** oshbx stops before anything runs, names the plugin, the drop-in and what bash said,
  and says `oshbx plugins disable docker-mcp`

### Requirement: A profile drop-in

A `profile.yaml` of a drop-in directory SHALL be the profile of the plugin in place of its own. oshbx SHALL read it
whole and merge nothing: it cuts no YAML.

#### Scenario: A profile replaced

- **WHEN** the drop-in directory of `docker-mcp` holds a `profile.yaml` whose `id` is `mcp-gateway`
- **THEN** `oshbx setup` reads that file and not the `profile.yaml` of the plugin,
  and the wants say `profile mcp-gateway` and no `mcp: every tool`

#### Scenario: A profile given

- **WHEN** the plugin `mine` has no `profile.yaml` and its drop-in directory has one
- **THEN** oshbx reads it as the profile of `mine`

### Requirement: A credential file

`credential VAR PATH` SHALL say that the value of the credential VAR is in the file PATH, which oshbx reads itself.
PATH SHALL be a regular file below the home directory of the user, after the expansion and following links.
It SHALL never be the home directory itself, nor a file below `~/.ssh`, `~/.gnupg`, `~/.aws` or `~/.password-store`.
It SHALL also never be below a configuration folder of OpenShell or of oshbx, or below the folder of the state of oshbx.
Another path SHALL stop oshbx before anything runs, which prints the line.

#### Scenario: A file that gives the credential

- **WHEN** a conf has `credential A_KEY ~/.config/mine/key` and the file has one line
- **THEN** `oshbx setup` gives the provider that line for `A_KEY`, and doesn't ask a credential plugin for it

#### Scenario: A secret store

- **WHEN** a conf holds `credential A_KEY ~/.ssh/key`
- **THEN** oshbx stops before anything runs and prints the line

#### Scenario: A link to a file outside the home

- **WHEN** a conf holds `credential A_KEY ~/.config/mine/key` and that path is a link to `/etc/profile`
- **THEN** oshbx stops before anything runs and prints the line

#### Scenario: A directory

- **WHEN** a conf holds `credential A_KEY ~/.config/mine` and it is a directory
- **THEN** oshbx stops before anything runs and prints the line
