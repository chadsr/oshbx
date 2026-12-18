# Tasks

The guide replaces `docs/reference.md` page by page, and each plugin has a page under `docs/src/plugins/`.
`oshbx-github-plugin` is archived: its row in the table of the plugins and its sentence on `origin` are kept.
The change has nothing to test: mdBook builds the site, `hk` runs that build, and the tests cover scripts alone.
The lint comes first, since a page is written against the rules it must pass.
The book comes next, since everything else depends on a build that fails where it should.

## 1. The lint

- [x] 1.1 Leave `.vale.ini` alone.
      The README, `docs/` and the README of each plugin and agent pass the rules that are there.
      Verify that `vale --output=line --minAlertLevel error README.md docs/src plugins agents` exits 0,
      and that `hk check --all` passes.
- [x] 1.2 In `.rumdl.toml`, add `[MD033] allowed-elements = ["details", "summary"]`
      and a `[per-file-ignores]` table with `"**/SUMMARY.md" = ["MD025"]`.
      Keep `flavor = "gfm"`.
      Verify that `rumdl check` passes on a page with a `<details>` block
      and on a `SUMMARY.md` with two headings of level 1, and that `rumdl fmt` leaves these headings as they are.

## 2. Tooling and the book

- [x] 2.1 In `mise.toml`, add `mdbook = "0.5.4"` to the tools and update `mise.lock` with `mise install`.
      Verify that `mise exec -- mdbook --version` prints `mdbook v0.5.4`,
      and that `hk check mise.toml mise.lock` passes.
- [x] 2.2 Create `docs/book.toml` (`src = "src"` and `create-missing = false`, nothing else in `[build]`),
      a `docs/src/` with `SUMMARY.md` and `index.md`.
      Build with `mise exec -- mdbook build docs`.
      Verify that `docs/book/index.html` exists,
      and that the build fails after the sidebar lists a page that has no file.
      Undo that before moving on.
- [x] 2.3 In `.gitignore`, add `/docs/book/`.
      Verify that `git status` prints the same before and after a build.

## 3. The lint step

- [x] 3.1 Add the `docs` step to `hk.pkl`, with the glob `docs/**` and a check that runs `mdbook build docs`.
      Verify that `hk check --all` passes,
      and that it fails with the name of the page after the sidebar lists a page that has no file.
      Undo that before moving on.

## 4. The guide

- [x] 4.1 Write `docs/src/SUMMARY.md` and the pages for a user
      (decision 4):
      `index.md`, `install.md`, `quick-start.md`, `sessions.md`, `sync.md`, `conflicts.md`, `commands.md`,
      `configuration.md`, `plugins.md`, `troubleshooting.md` and `uninstall.md`,
      from the content of `docs/reference.md` and `README.md` and in the voice of design 8.
      A part title in `SUMMARY.md` is a heading of level 1.
      The page of the plugins links each plugin and each agent by a relative link to its page, as `plugins/docker.md`.
      Keep the row of `github` and the sentence on `origin`.
      Delete `docs/reference.md`.
      Verify that `hk check docs` passes.
- [x] 4.2 Write `docs/src/writing-a-plugin.md` from the sections "Writing a plugin," "The policy," "Volumes"
      and "Extra checkouts" of the reference.
      The tables of hooks, declarations, variables and helpers remain complete,
      and a rule that had a paragraph gets a line or an example.
      The page says that plugins share one shell, with no isolation.
      Verify that each name of the four tables of the reference is in the page,
      and that `hk check docs/src/writing-a-plugin.md` passes.
- [x] 4.3 Spelling is the job of `typos`.
      Add to `_typos.toml` the words it rejects in the new pages.
      Verify that `hk check docs` passes.

## 5. The README

- [x] 5.1 Rewrite `README.md` (decision 3): the header with the badges and a navigation of one line, the introduction,
      features, prerequisites, installation, quick start, usage with the caution on sessions,
      four lines on writing a plugin with its caution, and development.
      It links to `docs/src/index.md` and to the site, and it leaves out the table of the plugins and the list of hooks.
      Verify that `hk check README.md` passes.

## 6. The page and the README of each plugin

- [x] 6.1 Move the documentation of each plugin and of the two agents to `docs/src/plugins/<name>.md`,
      in the voice of design 8 (decision 9).
      A link from one to the README of another becomes a relative link to its page.
      List each page in `SUMMARY.md`, under the page of the bundled plugins, and in the table of `plugins.md`.
      Verify that a build has `docs/book/plugins/docker.html`,
      and that `docs/book/toc.html` lists a page for each of them.
- [x] 6.2 Shorten the README of each plugin and agent (decision 9).
      It keeps the top of its page, and it adds how to turn the plugin on
      and a link to the page by its address on the site.
      It keeps the form the specs require and what they name for `openspec` and for `claude`,
      and it doesn't link to the docs by a relative path.
      Remove the assertions that pinned the text of a README,
      in `tests/bundled-plugins.bats` and in `tests/bundled-agents.bats`.
      Verify that `tests/bundled-agents.bats` and `tests/bundled-plugins.bats` pass,
      and that `hk check plugins agents` passes.

## 7. The site

- [x] 7.1 In `docs/book.toml`, set `[output.html]`: `site-url`, `git-repository-url`, and `fold`
      (`enable = true`, `level = 1`).
      Verify that a local build has `plugins/docker.html`, that no link of its pages ends in `.md`,
      and that the sidebar folds the pages of the plugins.
- [x] 7.2 Add `.github/workflows/pages.yml` (decision 11).
      It runs by hand and on a push to `main` that changes `docs/` or the workflow.
      The workflow has `contents: read`, and its job of deployment `pages: write` and `id-token: write`.
      The build job uses the actions of `ci.yml` pinned by commit.
      It runs `mdbook build docs` and uploads `docs/book`.
      The deploy job runs `actions/deploy-pages` in the environment `github-pages`, pinned by commit too.
      Verify that `hk check .github/workflows/pages.yml` passes, with jactionlint and zizmor.

## 8. Checks

- [x] 8.1 Verify that `bats --print-output-on-failure tests` passes and that `hk check --all` passes.

## Workflow follow-up

- Set the source of GitHub Pages of the repository to "GitHub Actions," push to `main`,
  and open `https://chadsr.github.io/oshbx/`.
- On the site, follow the sidebar and run a search,
  then open the page of a plugin from the page of the bundled plugins and follow a link from one plugin to another.
- Open the README of a plugin where oshbx is installed, and follow its link to the page on the site.
- Read the guide once as a new user, from `index.md` to a first session, and cut what wasn't needed.
- Archive the change once the tasks are complete.
