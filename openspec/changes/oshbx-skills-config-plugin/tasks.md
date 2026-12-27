# Tasks

The delta has nine scenarios.
Six get a test in `tests/skills.bats`.
Each test takes the name of its scenario and of the rule it belongs to.
A reviewer reads the other three, which say what a skill says,
because a test of those sentences breaks at each rewording.
The tests come first and fail, then the skills make them pass.

Tasks end with a test or a command.
The work runs without Docker and without a gateway.

## 1. The tests

- [ ] 1.1 `tests/skills.bats` on `common_setup`, with the six tests of decision 7.
      - `skills: A skill for each job (The two skills)` lists `skills/` and finds `oshbx-config`
      and `oshbx-plugin`. - `skills: The front matter of a skill (The front matter)` reads the front matter of each
      `SKILL.md` and finds `name` equal to its directory.
      It also looks for a `description` that mentions oshbx
      and runs to 40 characters at least. - `skills: A skill works on its own (One file)` finds `SKILL.md` alone in
      the directory of each skill. - `skills: A skill works on its own (No way to the guide)` searches a skill for
      `docs/` and for `github.io`, and the search comes back empty. - `skills: A skill keeps to 200 lines (The count)`
      counts 200 lines at most in each `SKILL.md`. -
      `skills: The example of the plugin skill (The wants of the example)` writes the first block fenced `conf` of
      `skills/oshbx-plugin/SKILL.md` to `plugins/NAME/plugin.conf` of the folder of the configuration, with `NAME`
      from its first line.
      It asserts status 0 and a first line of output that starts with `NAME:`
      and contains the description of the conf.

      Verify: `bats --print-output-on-failure tests/skills.bats` fails six times, each on a file that doesn't exist yet.

## 2. `skills/oshbx-config`

- [ ] 2.1 `skills/oshbx-config/SKILL.md` as decisions 2, 3 and 5 say.
      It starts with the front matter.
      The rules of decision 5 come before any command, and then comes the table from what the user wants to the command.
      After them come the keys of `config`, the files of its folder, a key for a profile,
      `oshbx diagnose` and the table from a symptom to its cause.
      The bundled plugins appear only as examples.

      Verify: `hk check skills/oshbx-config` passes, and the four tests that read the file pass for `oshbx-config`.

- [ ] 2.2 Read the two scenarios without a test, `A drop-in on a bundled plugin` and `Turning a plugin on`,
      of *The user stays in charge*.

      Verify by reading that each one says what its scenario says.

## 3. `skills/oshbx-plugin`

- [ ] 3.1 `skills/oshbx-plugin/SKILL.md` as decisions 2, 4 and 6 say,
      with the example of decision 6 as its first block fenced `conf` and with the checks
      that end at the user turning the plugin on.

      Verify: `hk check skills/oshbx-plugin` passes, and `bats --print-output-on-failure tests/skills.bats` passes six times.

- [ ] 3.2 Read the scenario without a test, `The wants of a plugin written`.

      Verify by reading that the file says to run `oshbx plugins wants NAME` and to show its output to the user.
      It also says that `oshbx plugins enable NAME` belongs to the user.

## 4. The package and the convention

- [ ] 4.1 `.gitattributes`: `/skills export-ignore`, beside `/tests`.

      Verify with an archive of a throwaway index that doesn't show `skills` and commits nothing:

      ```sh
      idx=$(mktemp)
      GIT_INDEX_FILE=$idx git read-tree HEAD
      GIT_INDEX_FILE=$idx git add .gitattributes skills
      git archive "$(GIT_INDEX_FILE=$idx git write-tree)" | tar -t | cut -d/ -f1 | sort -u
      ```

- [ ] 4.2 `AGENTS.md`: the line of decision 8 under Conventions, after the line on a new command.

      Verify: `hk check AGENTS.md` passes, and `wc -l AGENTS.md` counts 60 lines at most.

## 5. The whole

- [ ] 5.1 `review` reads the diff.
      It checks every command, key, hook, helper and refusal of the two skills against `oshbx`,
      `lib/oshbx/` and `plugins/`, and each line of the delta against the tests.
      Fix or answer each finding.
      After three rounds on one, stop and bring the plan.

      Verify by reading that every finding got fixed or answered.

- [ ] 5.2 The lint passes: `hk check --all`.

- [ ] 5.3 The suite passes: `bats --recursive --print-output-on-failure tests`.

- [ ] 5.4 The change validates: `openspec validate oshbx-skills-config-plugin --strict`.

## Workflow follow-up

- A trigger set of about twelve queries for the two descriptions, read by hand,
  comes up in the chat when the skills are written.
- Archive the change after the project's review requirements are satisfied.
- Verify the archived result: `openspec/specs/skills/spec.md` contains the delta,
  and `openspec validate --all --strict` passes.
- Propose `oshbx-package-without-docs`, which takes `docs/` out of a package.
- Ask whether oshbx should ask for a drop-in on a bundled plugin, in a change to `plugin-trust`.
  Such a change removes the rule of decision 5 from the skill.
- Answer open question 1 of the design, on where a user links the skills.
