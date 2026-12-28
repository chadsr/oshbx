# Design

## Context

- See `proposal.md` for the motivation.
- **The docs already point upstream in 13 places,** each after a line on what oshbx does with it.
  Every link goes to a page under `https://docs.nvidia.com/openshell/latest/`, without an anchor.
- **The documentation of OpenShell at v0.1.14** is the latest release, which `mise.lock` pins.
  It has a page for each subject here:
  - the support matrix, at `about/support-matrix`
  - the installation guides, at `about/installation`
  - the page of the gateway, at `how-it-works/gateways/overview`
  - the guide to a first agent, at `about/run-your-first-agent`
  - the policy advisor, at `how-it-works/policies/advisor`
- **A row of `troubleshooting.md`** is keyed by what a user sees and says what to do.
  What to do stays in the words of oshbx, and the page of upstream gets the link.
- **OpenShell drafts a rule from each blocked connection, in every sandbox,** whether or not the policy advisor is on.
  The user reviews the drafts with `openshell rule get <sandbox> --status pending`
  and approves one with `openshell rule approve`.
  An approved rule applies to the sandbox that runs, without a restart.
- **`oshbx setup` is an external updater.**
  It runs `openshell provider update` and then waits for each running sandbox to apply the update.
  Upstream reserves `stable_placeholder: true` for that case:
  the workload keeps one placeholder across the revisions of an update of the value alone.
  Without it, an agent that runs keeps the old placeholder, which a retained generation resolves to the old key.
- **The tests never read a page of the docs.** The requirement is for a reviewer.

## Goals / Non-Goals

**Goals:**

- A reader finds what OpenShell does on the page of OpenShell, never in a copy.
- The docs say what oshbx does with it, in a short lead-in before each link.
- Each choice that a read of upstream left open is decided, and written where the next change happens.

**Non-Goals:**

- A lint that fails when a page restates upstream.
  A linter can't read for meaning.
  A reviewer does.
- A check of the external links.
  The paths of the pages of upstream move between releases, and a click-through belongs to the review of a change.

## Decisions

1. **A page links upstream for what OpenShell does, and says only what oshbx does with it.**
   The lead-in is a line or two in the words of oshbx, with the message and what to do in oshbx.
   The page of upstream gets the rest.
2. **oshbx doesn't open `/sys/fs/cgroup`.**
   The default policy of OpenShell opens it read-only,
   for runtimes that read the CPU and memory limits of their container. oshbx doesn't set container limits,
   and nothing in the sandbox has a limit to read.
   Upstream cautions against the path where the mount shows cgroups beyond the sandbox.
   A comment at the top of `bases/alpine/policy.yaml` records the choice, beside the lines that it is about.
3. **The `github` plugin stays as the access of the user to GitHub.**
   The tutorial of upstream narrows a policy to one repository, for `git` and for `gh`.
   In oshbx, the token is the limit, and `docs/src/plugins/github.md` says so.
   A rule for one repository would break `gh` outside it.
   Adding one is a feature.
4. **oshbx doesn't turn on the policy advisor.**
   In oshbx the user approves a rule, and a host that the agent needs every time goes in a plugin.
   The new row of the troubleshooting links the page of the advisor as the option of upstream.
5. **`diagnose` checks no version of OpenShell, of Docker or of Podman.**
   A number in code is a copy of upstream that nothing updates.
   `install.md` links the support matrix,
   which gives the supported releases and the versions of the drivers and of the kernel.
