# Design

## Context

See `proposal.md` for the motivation.
The change builds on:

- **What the specs require of the README.**
  `packaging` asks for a subheading per way to install,
  each with `gh attestation verify` and its install and remove commands, one verify block before them,
  and the folder of the tree after.
  `portability` asks for the needs of the host and the sentence on Intel Macs.
  `sandbox-volumes` asks for `allow_driver_config = true`.
  `sessions` and `plugin-api` ask for two cautions.
  The runtime points at the README too
  (`lib/oshbx/setup.sh` and `lib/oshbx/diagnose.sh` say it lists what oshbx needs on the host).
- **What the specs require of the README of a plugin, and where it's read.**
  The specs put it in the directory of the plugin
  (`bundled-plugins`, `bundled-agents`)
  and say what it describes: what the plugin needs on the host and in the sandbox and what it declares,
  and for an agent what it registers, persists, copies in and removes.
  The README of `openspec` says when to open a repository with oshbx, and the README of `claude` names its profile.
  Where oshbx is installed, that README is the only text at hand: `docs/` isn't next to it.
- **What a package contains.**
  `packaging`: a package has `docs/` as `git archive` has it.
  Anything under `docs/` is in the package.
  A file at the root would need an entry in `.gitattributes`.
- **What mdBook 0.5.4 does**, read in its guide and tried on throwaway books:
  - A page of the sidebar must be inside the source folder, and an entry that points outside fails the build.
  - A page may be a symlink to a file outside. mdBook copies every file of the source folder
    that isn't markdown into the site, through a symlink as well.
  - With `create-missing = false`, a page of the sidebar that has no file fails the build.
    A page that the sidebar doesn't list is left out without a message.
  - Each relative link that ends in `.md` becomes `.html`, and mdBook doesn't check that the target exists.
  - The built-in `index` preprocessor renames a page named `README.md` to `index.md`,
    and a link to it still ends in `README.html`.
  - `{{#include path}}` opens the file,
    so its path can't pass through a folder that exists in the book alone. mdBook logs an include it can't resolve,
    leaves it on the page and exits 0.
- **The lint.**
  `hk check --all` runs every lint step, and the lint job of CI has every tool of `mise`.
  `mdbook` 0.5.4 is in the registry of `mise`.
  With the `.vale.ini` of today, vale reports 5,884 alerts over the 203 markdown files, 273 of them on the README,
  the docs and the README of each plugin.
  `write-good` now marks every form of "to be," and `ai-tells` has 137 rules at the level of an error.
  They match `holds`, `names`, `lands` and `ships`.
  The docs read as they do because they were written around those rules. rumdl doesn't need such care:
  `gfm` is its `standard` flavor, which already takes the extensions of GitHub, and MD057,
  which checks that a relative link exists, is on by default.
- **What's read today.**
  `docs/reference.md` has one link back to the README (line 3).
  No README of a plugin links to a file other than the README of another plugin.

The requirements are in `specs/`, which this document doesn't restate.

## Goals / Non-Goals

**Goals:**

- A user reads the README in two minutes and finds the page they need.
- The guide is self-contained on the site, with a sidebar and search.
- Each plugin has a page in the docs, and its README can be read where oshbx is installed, without `docs/`.
- One command proves that the site builds.
- No script of our own for the docs: the owner doesn't want to maintain one.
- The prose is short after the rewrite, and review alone checks its length.
- The prose lint accepts plain English, and the voice holds after the rewrite without a fight against the rules.

**Non-Goals:**

- A logo, a demo recording, a custom theme, versions of the docs per release, a blog.
- Publishing files of a plugin directory.
- Changing what the specs say about the README, or moving their requirements to the docs.
- A check of the links of the built site, or of the pages the sidebar doesn't list.
- The rename of `oshbx-plugin-groups`.

## Decisions

1. **mdBook builds the site.**
   It's free software (MPL-2.0), widely used, one binary pinned in `mise`, with search and GitHub-style alerts built in,
   and it doesn't need front matter: the markdown reads the same on GitHub.
   *Alternative:* GitBook, a proprietary service free for individuals only,
   which imports the markdown into its own site.
   *Alternative:* the Material theme for MkDocs, in maintenance mode since 9.7.0 (November 2025).
   *Alternative:* VitePress or Docusaurus: a Node toolchain and a lockfile for the same result.

2. **The book is in `docs/`.**
   `docs/book.toml` is the root of the book, `docs/src/` holds the pages and `docs/src/SUMMARY.md` the sidebar,
   where a part title is a heading of level 1.
   The output goes to `docs/book/`, which git ignores.
   The docs are self-contained and go into the package without an entry in `.gitattributes`.
   The source holds markdown only, since mdBook would copy anything else into the site.
   *Alternative:* `book.toml` at the root with `src = "docs"`, which adds a second file at the root,
   an entry in `.gitattributes` and the scripts of the book copied into the site.

3. **The README keeps what the specs require and links to the rest.**
   Header with the badges and a one-line navigation, then an introduction, features, prerequisites, installation,
   quick start, usage with the caution on sessions, four lines on writing a plugin with its caution, and development.
   The block that verifies a download and the uninstall steps are collapsed.
   Install and the quick start exist twice, in the README and in the docs:
   the specs require the former and a self-contained guide requires the latter.
   The README has the minimum.
   *Alternative:* a README of ten lines that links to the docs: the specs require more of it.

4. **The guide has twelve pages**, each with one job:

   | Page | Holds | Taken from |
   | --- | --- | --- |
   | `index.md` | What oshbx is, how a session runs in five steps, where to go next | README, Sessions |
   | `install.md` | Requirements, download and verification, the three ways, completions, what goes where | README |
   | `quick-start.md` | Turn plugins on, add a key, set up, run, pull | README |
   | `sessions.md` | What a session does, sessions side by side, commands refused meanwhile, the caution | Sessions |
   | `sync.md` | What a push sends, `--with` and `oshbx.with`, what a pull brings back, the limits of both | Pushes, Pulls |
   | `conflicts.md` | How to resolve each kind, when a pull stops, the refs that keep every version | Conflicts, the refs of a pull |
   | `commands.md` | Every command with its options | README, `setup`, `diagnose`, `ls`, `halt`, `prune`, completion |
   | `configuration.md` | The configuration folder, the keys, where the state and the scratch files live, the image, a base of one's own | The configuration folder, the image |
   | `plugins.md` | The bundled plugins in a table that links each page; how to turn one on | README |
   | `writing-a-plugin.md` | Anatomy, rules, hooks and their outputs, declarations, variables, helpers, a layer, network rules, volumes, extra checkouts | Writing a plugin, the policy, volumes, extra checkouts |
   | `troubleshooting.md` | Each problem with its fix | README, the edge cases of a pull |
   | `uninstall.md` | The steps, and what stays | README |

   A limit is stated where it applies.
   There's no separate list of limits.
   What only a maintainer needs leaves the docs and stays in the specs, as the names of the state and lock files,
   the rules of the exit status and the trust logic of an image after an interrupted build.

5. **Each plugin has a page under `docs/src/plugins/`, and its README can be read where oshbx is installed.**
   The page `<name>.md` holds the documentation of the plugin in full, in the voice of decision 8.
   The sidebar lists it under the page of the bundled plugins, and the table of that page links it.
   The README in the directory of the plugin is the top of that page,
   with the command that turns the plugin on and a link to the page by its address on the site.
   It doesn't link to `docs/` by a relative path, since that path leads nowhere where oshbx is installed.
   Everything the site publishes is under `docs/src/`.
   *Alternative:* a preprocessor of our own, `docs/preprocess.sh`
   (bash and jq),
   that adds a page per README, with `docs/check.sh` and `docs/links.sh` beside it for the sidebar and the links.
   It was built first, and the owner rejected it as too much custom scripting to maintain.
   *Alternative:* a symlink per plugin, from `docs/src/plugins/<name>/README.md` to the README in its directory.
   With the `index` preprocessor off, the page is `README.html` and every link to it works.
   The README then stays the only source.
   The price is a symlink per plugin and two lines of `book.toml`.
   Without those lines, every link to a plugin page breaks without a word.
   The owner chose to put everything under `docs/`.
   *Alternative:* no page for a plugin, only links from the docs to its README on GitHub.
   Then the plugins are neither in the search nor in the sidebar of the site.

6. **A link between two pages is a relative link to the markdown file.** mdBook turns each one into a link to the page,
   and rumdl checks at lint time that the file exists (MD057).
   *Alternative:* links written for the site: they'd break on GitHub and in an installed package,
   where the docs are read too.

7. **`book.toml` keeps mdBook's defaults, apart from `create-missing = false`.**
   No page is named `README.md`, so the rename of the `index` preprocessor has nothing to do.
   With `create-missing = false`, the build fails for a page of the sidebar that has no file.
   *Alternative:* the defaults alone: mdBook would create the missing page as an empty file and publish it.

8. **The voice and the form.**
   Plain English, second person, a sentence of at most about 25 words.
   A caption before each code block, the language named in the fence.
   A table for commands and options.
   An alert (`> [!NOTE]`, `> [!TIP]`, `> [!WARNING]`, `> [!CAUTION]`) for the cautions alone,
   which are the two the specs require, a key that gives an agent the identity of the user,
   and the loss of unpulled work.
   No paragraph past 120 words, which review alone checks.
   The rules of `.vale.ini` that are there enforce the rest of the voice
   (decision 13):
   contractions, the Oxford comma, a heading in sentence case, a lower-case word after a colon,
   a line of code of at most 80 columns, and no parentheses or semicolons.
   Spelling is the job of `typos`.

9. **The README of each plugin is short and can be read where oshbx is installed.**
   It keeps the form the specs require: what it needs on the host and in the sandbox and what it declares,
   and for an agent what it registers, persists, copies in and removes.
   It keeps what they name for `openspec`, the moment to open a repository with oshbx.
   For `claude`, the README gives the `anthropic` plugin.
   It also gives the entry `openshell/ANTHROPIC_API_KEY` of `pass` and the `x-api-key` header.
   Each one says how to turn the plugin on, and a plugin that reads credentials gives the command that adds one.
   Its one link to the docs is the address of its page on the site.
   The notes for maintainers of the two agents
   (the versions checked, the packages compared) are on their pages, under a last heading, "Notes for maintainers."
   The assertions that pinned the text of a README leave `tests/bundled-plugins.bats` and `tests/bundled-agents.bats`,
   since the tests cover scripts alone by choice of the owner.

10. **One lint step builds the site.**
    The `docs` step of `hk.pkl` runs `mdbook build docs` when a file of `docs/` changes, and under `--all`.
    A page of the sidebar that has no file fails it.
    The `docs` step is the only check of the site. mdBook has no check for a page the sidebar doesn't list,
    and it rewrites every link the same way.
    The tests cover scripts alone, and the change has none.
    The suite passes where `mdbook` isn't installed, since the build runs in the lint.
    *Alternative:* a test of the suite that needs `mdbook`:
    the job of the unit tests and the busybox job don't install it.

11. **`pages.yml` builds and publishes.**
    It runs on a push to `main` that changes `docs/` or the workflow itself.
    It installs the tools of `mise`, builds the book and uploads `docs/book`.
    A second job deploys it with the actions of GitHub Pages,
    pinned by commit as the other workflows are. mdBook writes relative links,
    and the site works under `/oshbx/` without a setting.

12. **This change writes in the vocabulary of today.**
    `oshbx-plugin-groups` merges `agents/` into `plugins/` and renames hooks.
    Its tasks rename the docs.
    The pages of the agents are under `docs/src/plugins/` already,
    and the relative links inside `plugins/` and `agents/` keep their depth when the folders merge.

13. **The docs pass the lint that is there, and no rule changes for them.**
    The owner rejected a section of `.vale.ini` for prose for readers.
    It took `ai-tells` out as a whole, and turned `write-good.E-Prime`, `write-good.Passive`, `proselint.CurlyQuotes`,
    `Vale.Spelling` and `Google.Headings` off for the README, `docs/` and the README of each plugin and agent.
    Those files follow the rules of the repository instead, and `hk check --all` passes on them.
    In `.rumdl.toml`, MD033 allows `details` and `summary` for the collapsed blocks,
    and MD025 is ignored in `SUMMARY.md`, where a part title is a second heading of level 1.
    Without that line, `rumdl fmt` demotes the part titles and the sidebar loses its parts.
    `flavor = "gfm"` stays.
    `openspec/` keeps the rules it has.
    Its errors are being fixed apart from this change, and this change doesn't write a rule for it.
    *Alternative:* no rule of prose for `openspec/**`: rejected by the owner, who wants it linted.
    *Alternative:* a `TokenIgnores` line for the acronyms every reader knows, as `MCP` and `POSIX`:
    it moves the alerts of `Google.Acronyms` to other words instead of removing them.
    *Alternative:* to pin the packages of vale by the URL of a release.
    That would help, since a package named alone brings its latest release overnight,
    but that line belongs to whoever maintains the lint.

## Risks / Trade-offs

- [`mdbook` 0.5.4 isn't installed by `mise` in CI:
  only `mise ls-remote` was run] → Task 2.1 installs it and prints its version.
- [Prose without a test on its paragraphs grows long] → rumdl and vale hold the style, and review holds the length.
- [Install and the quick start exist twice and can drift] → The README has three short blocks
  and links to the page beside them.
- [The vocabulary changes when `oshbx-plugin-groups` lands] → That change is breaking on its own
  and renames the docs it touches.
  This one adds nothing to it.
- [`README.md` and `docs/reference.md` have the uncommitted edits of `oshbx-github-plugin`:
  the row of `github` and the sentence on `origin`] → This change applies after it,
  and the page of the plugins and `sync.md` keep both.
- [`typos` may reject a new word, as `mdBook`] → Task 4.3 adds it to `_typos.toml`.
  Spelling is no longer vale's job: `Vale.Spelling` is off.
- [`rumdl fmt` would demote the part titles of `SUMMARY.md`,
  and the sidebar of mdBook would have no parts] → Task 1.2 ignores MD025 in that file, before task 4.1 writes it.
- [`.vale.ini` has edits that aren't committed] → This change doesn't touch that file.
- [An edit of `.gitignore` returns as a conflict of a merge] → One line, `/docs/book/`.
- [A file under `docs/src/` that the sidebar doesn't list is left out of the site without an error] → mdBook has no
  check for it.
  The owner chose a solution without a script.
  A new page comes with its line in the sidebar.
- [No tool checks the links of the built site] → Every link between pages is a relative link to a markdown file. rumdl
  checks at lint time that the file exists (MD057), and mdBook rewrites each link the same way.
- [The README of a plugin and its page share lines and can drift] → The README is the top of its page.
  An edit of one is an edit of both.
- [The link of a README to its page is dead until the site is published] → The first publish is the owner's follow-up.
- [A change in flight that bundles a plugin leaves that plugin without a page] → Such a change writes the page
  and its line in the sidebar, as this one does for the plugins of today.
  The row in the table comes with them.

## Migration Plan

For a user, the commands, the configuration and the plugins are the same.
The README and the docs change in one commit, and the links from the runtime messages still point at the README.
The README of each plugin gets shorter, and keeps what a user needs where oshbx is installed.

The owner of the repository sets the source of GitHub Pages to "GitHub Actions" once, before the first publish.
To roll back, revert the commit and disable the workflow.

## Open Questions

- The address of the site: `https://chadsr.github.io/oshbx/` unless the owner sets a domain.
  It's one line in `book.toml`, one link in the README and one in the README of each plugin.
- Whether the pages of the plugins are folded in the sidebar until opened: `fold.level = 1` does it,
  to be judged on the built site.
