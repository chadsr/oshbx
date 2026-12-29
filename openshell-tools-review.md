# OpenShell tooling review: osbox vs osbx vs `oh-my-openshell`

Updated 2026-12-08.
Status: **complete**. osbx, `oh-my-openshell` and its adoption signals are reviewed.

Scope: our `osbox` (dotfiles package `openshell/`) against two third-party tools built on OpenShell.
Method: reading source and docs only.
Nothing was built or run.
`openshell` and `docker` are not available in the review sandbox.
Findings marked "read" were confirmed a second time at the cited line.
The rest are one reader's notes.
Clones: `/tmp/opencode/openshell-project` (osbx), `/tmp/opencode/oh-my-openshell` (osh).

## 1. Summary

- Each tool uses the same `openshell` CLI, gateway and Docker.
  The overlap with osbox is mostly that plumbing.
- osbx answers the central question the opposite way: the agent works on a live read-write mount of your tree,
  including `.git`. osbox snapshots the tree and merges the work back with git.
  Most other differences follow from that.
- osh is a different kind of tool.
  It holds a portable OpenShell config and a terminal dashboard,
  plus an MCP server through which a host agent creates sandboxes.
  Its host-side code is careful, and it is heavily tested.
  The isolation defaults are weaker than osbox's.
  The MCP tools can build images, delete sandboxes and grant repository access without a confirmation in code (§4.4).
- osbox is stricter than osbx on every security axis compared, and stricter than osh on isolation, network,
  MCP and supply chain.
- Recommendation: keep osbox.
  Take four small things from the other two (§5), add GPU passthrough as designed in §6, fix five osbox items (§7).

## 2. At a glance

| | osbox (ours) | osbx | `oh-my-openshell` (osh) |
|---|---|---|---|
| Repo | dotfiles `openshell/` | `jonaswre/openshell-project` | `Guilospanck/oh-my-openshell` |
| What it is | Run one agent for a git repo in a sandbox and merge its work back | Drop-in replacement for Docker `sbx`, with NVIDIA GPUs | Portable OpenShell config, `osh` dashboard, MCP server |
| Language, size | bash, ~1.8k lines | Rust, ~16.9k lines in `src/`, plus a GUI | Rust, ~62k lines |
| Platforms | Linux | Linux x86_64, aarch64 | macOS, Linux |
| Agents | OpenCode (one, via plugin) | 11 built-in | Claude Code, pi |
| Workspace | snapshot in, git three-way merge out | live read-write bind mount; copy mode optional | kept sandbox; optional bind mount of a host folder, read-only by default |
| Commands | 10 | about 30 command groups | dashboard, about 15 CLI commands, 14 MCP tools |
| GPU | none | NVIDIA through CDI | none found |
| Activity | in dotfiles | first commit 2026-12-03, 10 commits in 3 days | first commit 2026-10-20, 341 commits |
| Release | none | v0.2.0 (2026-12-07) | v0.8.0 (2026-11-26); 25 releases since 2026-10-28 |
| Authors | you | 1 | 1 (296 of the 341 commit bodies have co-author or generated trailers) |
| Adoption | n/a | 0 stars, 1 to 3 downloads per release asset | 0 stars, 0 forks, 186 downloads across 25 releases |
| Tests | 109 bats cases in `osbox.bats` (141 in all) | 12 CLI, 91 unit | 1,009 Rust tests (grep count), 46 e2e scenarios; no CI workflow runs them |
| Install | stow | `curl … \| sh` from `main`, builds from source | Homebrew, `install.sh`, release archive |
| License | n/a | Apache-2.0, declared in `Cargo.toml` only | MIT |

Upstream: OpenShell moved to `ai-openshell/openshell` and joined the CNCF Sandbox on 2026-11-10.
The latest release is v0.1.11 (2026-12-01). osbx follows the Docker kit specification, which is experimental,
with a final version planned for Q4 2026.

## 3. osbx

### 3.1 What it is

One static binary keeps sbx's commands, flags, exit codes and output formats, and adds host NVIDIA GPUs through CDI.
Flow: host, `osbx`, `openshell` CLI, OpenShell gateway, Docker with CDI, sandbox.
OpenShell keeps its state, and osbx keeps a state of its own
(sandbox records, network rules, kits, MCP servers). osbx renders its network rules into each sandbox's policy.

### 3.2 Overlap with osbox

| Area | osbox | osbx |
|---|---|---|
| Setup | `osbox setup`: profiles and providers from `pass` | `osbx setup` sets up a gateway container with a CUDA image and a policy preset, and imports secrets |
| Run, list, stop | `osbox [dir]`, `ls`, `stop` | `run`, `exec`, `cp`, `ls`, `stop`, `rm`, `prune`, `inspect` |
| Persistent state | `<sandbox>-data` and `<sandbox>-state` volumes | home kept across stop and start; `template save` |
| Secrets | provider profiles, placeholder substituted at the proxy | same mechanism, plus `secret set`, OAuth, custom secrets |
| MCP | host Docker MCP gateway with a tool allowlist | `mcp add`, `auth`, `load`; no tool-level allowlist |
| Agent instructions | root-owned `/etc/opencode/sandbox.AGENTS.md` | per-agent file, text managed between `<!-- sbx:… -->` markers |
| Idle sandboxes | stopped when the command ends; `osbox halt` at gateway stop | stopped when the last session ends |

### 3.3 Workspace model

| | osbox | osbx, live (default) | osbx, copy |
|---|---|---|---|
| Host edits visible in the sandbox | at the next `osbox` or `push` | immediately | at `sync push` |
| Sandbox work reaches the host | `osbox pull`, or at exit | immediately | `sync pull` |
| Conflicts | git three-way merge with markers; host work is never undone | none | none; overwrites, never deletes |
| Backup before writing | three refs under `refs/osbox-sync/` plus restore copies | none | none |
| Destructive agent git (`reset --hard`, `clean -fdx`, hooks in `.git`) | stays in the sandbox | hits the host tree and `.git` | contained until the next pull |
| Interrupted pull | resumable | n/a | partial overlay, no journal |
| Cost per start | bundle plus full tree upload | none | upload at create, download per pull |
| Host dev server sees edits | no, it serves the snapshot | yes | no |
| Git worktrees | one sandbox per worktree | git directory mounted only through the shim | `.git` file not uploaded |

### 3.4 Security defaults

| Area | osbox | osbx | Stricter |
|---|---|---|---|
| Workspace | volumes only, no host bind mounts | host tree and `.git` read-write | osbox |
| Secrets | from `pass`; bound to one host and one binary | global, every sandbox, every binary, full access | osbox |
| Network | one static file: about 60 hosts, 443, mostly read-only, per binary; forge push denied | `balanced` preset: about 110 hosts on 80 and 443, any binary; `allow-all` switches on automatic approval | osbox |
| Filesystem | Landlock `hard_requirement`; agent config root-owned | Landlock `best_effort`; `/dev/shm` writable | osbox |
| MCP | tool allowlist at the proxy | none | osbox |
| Gateway | package gateway, settings untouched | managed gateway: TLS off, unauthenticated, AppArmor unconfined, resource admission off | osbox |
| Supply chain | digest pins, `npm ci --ignore-scripts`, renovate | tag-only base image, unpinned npm, seven `curl \| sh` installers, gateway `:latest` as root with host networking | osbox |

### 3.5 Findings

| # | Severity | Finding | Where | Confirmed |
|---|---|---|---|---|
| 1 | High | Kit capability `ssh-agent@1` defaults to unrestricted and is granted without a prompt | `src/kits.rs:1072`, `src/kitrun.rs:85-92` | read |
| 2 | High | Live mount leaves the host `.git` writable. A planted hook or `core.fsmonitor` runs at the user's next git command | `src/plan.rs:59-68` | read |
| 3 | Medium | `kit.requireSignature` accepts any signer | `src/kitrun.rs:146` | |
| 4 | Medium | Managed gateway: no TLS, unauthenticated, bind mounts on, resource admission off | `src/gateway.rs:51-55`, `:71-75` | read |
| 5 | Medium | Any sandbox can read any global secret in full | `src/secrets.rs:201-204`, `:216`, `:218` | |
| 6 | Medium | `open-url` and `clipboard` granted without confirmation | `src/kitrun.rs:52-63` | read |
| 7 | Medium | `kit inspect` and `kit validate` run `docker build` on the kit's Dockerfile | `src/kits.rs:219-237` | |
| 8 | Medium | Under `allow-all`, private address ranges open on every non-web port | `src/netpolicy.rs:510-539` | |
| 9 to 16 | Low | State files written with the default umask, a zero-byte token fallback, and a shim that forwards some variables in clear. `allowedSources` uses a bare prefix match; `--clone` does not escape the directory name; T3 filter passes non-JSON bodies | `src/state.rs:282-286`, `src/kitrun.rs:75-79`, `src/shim.rs:647-664`, `src/kits.rs:181`, `src/sandbox.rs:349-359`, `src/t3filter.rs:249` | partly |

### 3.6 What osbx has that osbox lacks

osbx adds GPU passthrough, kits (the Docker kit specification, v1 to v3), templates and environments (`sbxenv.yaml`).
It adds port publishing, `policy approval` and `policy log`, OAuth for Codex and MCP, and an MCP registry.
It also has a skills store, agent shims, a desktop GUI and `--format json`.

What osbox has that osbx lacks: the plugin hooks, the git three-way merge and per-repository `mise install`.
It also has `pass` as credential store, an MCP tool allowlist and `discard` with a kept ref.

## 4. `oh-my-openshell` (osh)

### 4.1 What it is

| Part | What it is | Evidence |
|---|---|---|
| Portable config | Embedded in the binary and written to `~/.local/share/osh`. It holds gateway configs for Docker (main on Linux, a second on `127.0.0.1:17671`), Podman and a macOS VM, plus `sandbox-policy.yaml`. It also holds `toolchains.toml` (13 host groups, GET and HEAD only, `git-upload-pack` without push) and images for `claude_code` and `pi`. Provider profiles in it cover Claude Code, GitHub, Forgejo, Go, JS, npm, PyPI and Rust | `README.md:57-61` |
| `osh` | Dashboard (Sandboxes, Providers, Profiles, Images, Gateways, MCP, embedded shell, port-forward prompts). Commands are `doctor`, `setup`, `gateway add`, `remove`, `restart`, `vm-size`, `reset`, `upgrade`, `uninstall` and `sync-agents`. Headless commands are `sandbox list`, `create`, `delete`, `exec`, `apply` and `mcp`, with one JSON line on stdout | `README.md:16-30`, `:135-142`, `:685-694` |
| MCP server | 14 tools: `sandbox_list`, `create`, `delete`, `exec`, `apply`, `job_status`, `output`, `cancel`, `sandbox_repo_grant`, `revoke`, `sandbox_options`, `image_guide`, `build`, `delete`. The server talks over stdio, or HTTP at `127.0.0.1:17800/mcp` with a bearer token. The caller is an agent on the host | `tui/core/src/mcp.rs:583-596`, `README.md:745-753` |

The tool is for a developer who runs gateways, sandboxes and providers by hand.
The config is kept in a dotfiles submodule.
The agents are Claude Code and pi.

### 4.2 Workspace and git flow

- Code enters through an opt-in live bind mount, or not at all.
  `share {path, rw}` becomes a bind mount of the host folder at `/sandbox/<name>` (`tui/core/src/sandbox.rs:397-405`).
  Sharing is off by default (`--allow-share`) and read-only by default (`README.md:710`).
  Over MCP, `mcp.allow_share` defaults to false (`README.md:646-648`).
- Every gateway config enables bind mounts and driver config and disables resource admission:
  "Raw host bind mounts have no label resolver" (`gateway-linux.toml:11-18`).
- The filesystem policy makes the system directories read-write inside the sandbox, `/dev` and `/proc` included,
  with Landlock `best_effort`.
  The file's rationale: "The sandbox is the boundary" (`sandbox-policy.yaml:1-5`, `:13-29`).
- Sandboxes are kept until deleted.
  `/sandbox` survives stop and start.
  Volumes aren't configured (`README.md:548-549`).
- Git: nothing is merged back.
  A repo grant attaches a token provider scoped to one repository to a running sandbox without recreating it,
  then configures a git credential helper.
  GitHub only; other forges get a "not configured" note (`tui/core/src/ops.rs:1064-1105`, `:1111-1123`).

Like osbx, osh relies on the sandbox boundary and does nothing to hide host work from the agent.
Unlike osbx, its mount is opt-in and read-only by default.

### 4.3 Lifecycle, tests, maturity

- Sandbox names are at most 19 characters (OpenShell's limit), with at most 32 providers.
  A one-shot sandbox deletes itself.
  A kept sandbox defaults to the `claude-code` image (`README.md:745`).
- `image_build`: agent-written Dockerfiles are vetted with the runtime's parser and lint.
  Verify commands run in a clean environment, and the image is removed when they fail.
  The build runs in an empty folder, which keeps an existing image from being overwritten (`README.md:745`).
- Tests: 1,009 `#[test]` by grep count (414 in `tui/core/src`, 595 in `tui/src`).
  The repo has 46 end-to-end scenarios, 3,439 lines of test scripts and a real-sandbox check script.
- CI: only `release.yml` on `v*` tags, which "has not yet run on GitHub" (`README.md:80-81`).
  A workflow that runs the tests doesn't exist.
- Stated gap (`README.md:376-378`): the Podman and VM gateways have only been tested up to a connected gateway on Linux.
  A real microVM was never booted, and nothing has run on a real Linux desktop.
  `AGENTS.md:96-100` describes a KVM run with a known failure.
- Docs: an 823-line manual; 3 specs and 7 plans under `docs/superpowers/`, dated 2026-10-27 to 11-17.
- Adoption, checked 2026-12-08.
  The repository has 0 stars and 0 forks, and no issues ever.
  It has 3 pull requests, all the author's own, and 186 asset downloads across 25 releases, 1 to 15 per release.
  `install.sh` and the author's Homebrew formula fetch the same assets, so downloads by others cannot be told apart.
  No mention was found outside the author's own repositories (a dotfiles submodule, a Homebrew tap).
  Upstream OpenShell docs, nixpkgs, Homebrew core, Hacker News and Reddit don't mention it.
  The code search that returned nothing also misses the author's own formula, so "not found" is weak evidence.

### 4.4 Security

| Area | osbox | osh | Stricter |
|---|---|---|---|
| Secrets | `pass` (GPG-encrypted); MCP token in a 0600 file | tokens in plaintext owner-only files; only names are passed around; a stored token is the allow-list and is never read from the environment | osbox |
| Network | one static file, per binary, forge push denied | per-provider HTTP-level rules, read-only by default; push denied by default; but about 35 toolchain hosts are open to every program | osbox |
| Isolation | volumes only; Landlock a hard requirement | every gateway config enables raw bind mounts and driver config with admission off; Landlock best-effort; `/dev` and `/proc` read-write | osbox |
| MCP | tool allowlist at the proxy; tools run in containers | loopback listener, Origin check, token re-read per request. Exec, delete, image build and repo grants still run on the host runtime without a confirmation in code | osbox |
| Host boundary | arguments passed as an array after `--`; sandbox output validated | no shell, closed schemas, quoting helpers, pinned Docker key | osh |
| Supply chain | digest pins, `npm ci --ignore-scripts`, renovate | tag-pinned bases, npm `latest` with lifecycle scripts, unsigned releases, checksum from the same release | osbox |

| # | Severity | Finding | Where | Confirmed |
|---|---|---|---|---|
| 1 | High | MCP tools that act on the host runtime run without a confirmation in code. `image_build` builds unless the agent itself passes `dry_run`. "show the user" is a returned string, and `sandbox_delete` and `sandbox_repo_grant` dispatch directly. The restraints are prompt text | `tui/core/src/mcp.rs:374-378`, `:406-409`, `:466-467`; `tui/core/src/ops.rs:669-679` | read |
| 2 | Medium | A repo grant opens GitHub's GraphQL endpoint read-write, not scoped to the repository | `tui/core/src/ghrepo.rs:696-700` | read |
| 3 | Medium | Raw host bind mounts and driver config enabled, resource admission off, in every gateway config; the gateway accepts them from any caller that reaches it | `gateway-linux.toml:11-18`, `gateway.toml:10-15`, `gateway-podman.toml:13-17`, `gateway-docker.toml:20-24` | read (Linux) |
| 4 | Medium | Landlock `best_effort`; system directories, `/dev` and `/proc` read-write | `sandbox-policy.yaml:13-29` | read |
| 5 | Medium | Toolchain hosts open to every program; the file concedes `storage.googleapis.com` and `githubusercontent.com` reach anyone's files | `toolchains.toml:4-11` | read |
| 6 | Medium | Image supply chain: tag-pinned base, Claude Code installed at `latest` with lifecycle scripts allowed | `images/Dockerfile-claude_code:4`, `:7-10` | read |
| 7 | Medium | Release path. The checksum comes from the same release. Signing and provenance are missing. Actions are pinned by mutable tag, with `contents: write` workflow-wide. `osh setup` runs OpenShell's installer from `main` without a checksum | `install.sh:35-41`, `.github/workflows/release.yml:9-10`, `:18-19`, `tui/src/setup.rs:15-16` | read (first three) |
| 8 to 13 | Low | No dependency audit, gateway and MCP units that set only `UMask=0077`, and a GitHub apt key that is not fingerprint-checked. Predictable temp directories; secret scanning opt-in, not in CI, skips `tui/src/*.rs`; a sandbox program can write the host clipboard | `tui/src/gwops.rs:368-375`, `tui/src/mcpsvc.rs:57-63`, `images/Dockerfile-claude_code:31-33`, `tui/core/src/ops.rs:491-493`, `.gitleaks.toml:15-16`, `tui/src/term.rs:325-333` | |

The risk that matters for an osbox user is finding 1.
With osh's MCP service installed, a misled agent can build images or delete sandboxes without a human in the loop.
It can grant repository access the same way.
Precondition: the service is installed and the agent is misled.

### 4.5 What osh has that osbox lacks

| Has | Why it matters | Where |
|---|---|---|
| Background jobs with output offsets and cancel | Long agent commands without a held terminal | `tui/core/src/jobs.rs` |
| Repo-scoped git grant on a running sandbox | osbox's README lists pushing to GitHub as a limit | `tui/core/src/ops.rs:1064-1105`, `openshell/README.md:71` |
| Image verify commands in a clean environment | Catches a broken image at build time | `tui/core/src/ops.rs:630` |
| Port-forward prompts | Same gap as osbox (§5) | `tui/src/ports.rs` |
| Real-sandbox checks | Caught a tmux failure that the unit tests missed | `tests/sandbox/checks.sh:8-9` |

What osbox has that osh lacks:

- the merge back that never undoes host work
- no host path mounted
- the plugin protocol with hooks
- a deny-by-default policy with `pass` placeholders
- persistent volumes per plugin

## 5. What to take from the other two tools

### 5.1 From osbx

| From osbx | Verdict | Cost |
|---|---|---|
| Tell the agent what it runs in (`src/context.rs:162-285`); ours is one line | Taken | about 10 lines in `images/opencode/sandbox.AGENTS.md` |
| `diagnose` that points to the failing link (`src/setup.rs:117-222`) | Taken | about 20 lines, one bats case |
| Port publishing (OpenShell 0.1.11 `forward start [BIND:]PORT NAME`, same port both sides) | Only for dev-server previews; needs an `osbox up` that leaves the sandbox running | about 8 lines |
| `-D`, printing every `openshell` call | Do it when next debugging osbox | 3-line wrapper, about 12 call sites |
| Live policy apply, marker-managed instruction files, templates, kits, MCP registry, shims, GUI | Skip | recreate-after-pull is the safer contract; the rest is a different product |

Not to copy: the live read-write bind mount, `landlock: best_effort`, a gateway without TLS or auth, the unpinned image,
the zero-byte token fallback.

Proposed content for the guidance file (loaded through `sandbox.jsonc:4`):

- You run in a snapshot of the user's tree.
  Edits the user makes now, and gitignored files, are not here.
- Work returns through a git merge: commit on the branch you started from, or leave edits uncommitted.
  Stashes, and commits on a branch you switch away from, stay in the sandbox: the user does not get them.
- Changes to `.gitignore` and `.gitattributes` come back as a conflict, not applied.
- You don't have root or sudo.
  Install into user space.
- An HTTP 403 is the egress proxy.
  Don't try other mirrors or disabled TLS verification.
  Tell the user which host failed and ask.
- API keys are placeholders: never print them or ask for a key to be pasted.

`osbox diagnose` runs these checks in order.
It looks for `openshell` on PATH, an answering gateway, `docker info`, `profiles.sha256`, a provider per profile,
the image, and the `docker-mcp` token and socket.
Each failure prints the remedy that its error message already uses.

### 5.2 From osh

| From osh | Verdict | Cost |
|---|---|---|
| A real-sandbox check script (`tests/sandbox/checks.sh`); osbox's tests run against a mock `openshell` | Taken: `tests/openshell/real.sh`, run by hand, runs `osbox` on a scratch repository against the real gateway. It's also the GPU probe (§6) | about 30 lines |
| Image verify commands after the build (`tui/core/src/ops.rs:630`) | Taken: run `opencode --version`, `git --version`, `mise --version` in the fresh image with no network | about 10 lines, in the `opencode` plugin's `image_built` hook |
| Hardened systemd units (`NoNewPrivileges`, `ProtectSystem=strict`, `PrivateTmp`) | Optional, on `osbox-halt.service`; check that `osbox halt` still reaches the gateway | 4 lines |
| Background jobs, repo-scoped git grant, dashboard | Skip | different product; the grant widens what an agent can push |

Not to copy:

- Landlock best-effort with read-write system directories
- bind mounts enabled before anyone asks for one
- toolchain hosts open to every program
- host-reaching MCP tools without a confirmation in code

Not used: the gateway's own `--block-network` with `allowHosts`.
Open bugs report that `--block-network` is ignored on two container launch paths (#610) and
that it breaks Brave Search (#627).

## 6. GPU passthrough design (NVIDIA, AMD, Intel)

One mechanism serves NVIDIA, AMD and Intel alike.
For each of them, the host generates a CDI spec for the device.
The driver config then has an explicit `cdi_devices` entry for the device.

- Always pass explicit names.
  OpenShell validates them for any vendor.
  Bare `--gpu` round-robins over `nvidia.com/gpu=` names only.
- Shape: `--gpu N` with `{"docker":{"cdi_devices":[…],"mounts":[…]}}`, where N equals the list length.
  Docker's driver config accepts only `cdi_devices` and `mounts`.
- Host prerequisites, outside the plugin: the kernel driver; the vendor CDI generator; Docker 28 or newer
  (CDI on by default from 28.2).
  `allow_driver_config = true` is already set in `gateway.toml`.
- Landlock gap (inferred): OpenShell adds NVIDIA device paths itself, but not `/dev/dri` or `/dev/kfd`.
  AMD and Intel need explicit `read_write` entries.
- Userspace: NVIDIA libraries come from the host through CDI.
  ROCm and Intel compute-runtime must be in the image.
  Neither supports Alpine.
  The GPU image needs a glibc base.
- GPU devices are exempt from OpenShell resource admission (documented as temporary).

| | NVIDIA | AMD (ROCm) | Intel (Arc, iGPU) |
|---|---|---|---|
| CDI generator | `nvidia-ctk cdi generate --output=/var/run/cdi/nvidia.yaml` | `amd-ctk cdi generate`, writes `/etc/cdi/amd.json` | `cdi-specs-generator --naming classic --cdi-dir /etc/cdi gpu` |
| Device nodes | `/dev/nvidia*` | `/dev/kfd`, `/dev/dri/renderD*` | `/dev/dri/card*`, `/dev/dri/renderD*` |
| Userspace | driver libraries from host; CUDA toolkit in image | ROCm in image | compute-runtime in image |
| CDI names | `nvidia.com/gpu=INDEX`, `=all` | `amd.com/gpu=N`, `=all` | `intel.com/gpu=cardN` |
| Self-test | `nvidia-smi -L` | `amd-smi` | `clinfo`, `zeinfo` |

| Piece | Change |
|---|---|
| `plugin.sh` (core) | New declaration `osbox_gpu`, about 3 lines next to `osbox_persist` (`:51-58`) |
| `lifecycle.sh` (core) | `gpu_devices()` lists every GPU CDI device. `mounts_json()` (`:48-65`) adds `cdi_devices`. `create_sandbox` (`:67-84`) passes `--gpu N`. With no devices, `die` reports the fix. About 15 lines |
| `plugins/gpu/` | Opt-in by `OSBOX_GPU=1`; self-check at session start (`nvidia-smi`, `rocminfo` or `clinfo` lists a device, or stop). About 16 lines |
| `plugins/opencode/plugin.sh` | Selects `images/opencode-gpu` when `OSBOX_GPU=1`. 2 lines |
| `images/opencode-gpu/Dockerfile` | glibc base with CUDA, the ROCm HIP runtime and Intel compute-runtime; shared files symlinked from `images/opencode/` |
| `policies/opencode.yaml` | `read_write` gains `/dev/dri` and `/dev/kfd`; missing paths are skipped, so hosts without them are unaffected |
| `renovate.jsonc:81` | Add the new image directory to `matchFileNames` |
| Tests | Assert `--gpu` and `cdi_devices` on the logged create line (the mock at `tests/bin/openshell:81-91` already records and ignores unknown arguments) |

A standalone plugin cannot own this, because osbox allows one image and one policy.
The smallest complete change is two lines in the opencode plugin.
Toggling `OSBOX_GPU` changes the image, and the normal pull-then-recreate follows.
A GPU is shared hardware an agent can hang, and it stays opt-in for that reason.

To settle on a GPU machine before writing code (the first three change the code):

1. Discovery source: does `docker info` expose discovered CDI devices?
   Fallback: scan the spec directories (YAML for NVIDIA and Intel, JSON for AMD).
2. Landlock scope: is one `/dev/dri` entry enough, and do NVIDIA's automatic paths appear with explicit names too?
3. Device node owner and mode inside the sandbox.
   If a node isn't world-writable, the image needs `video` and `render` group lines.
   Those GIDs differ per distribution.
4. Versions: ROCm and CUDA in the image must not exceed what the host driver supports.
5. Lint: `openshell policy lint` must accept the two new paths on a machine without them.

Probe: `docker info --format '{{json .CDISpecDirs}}'` and `ls -l /etc/cdi /var/run/cdi /dev/dri /dev/kfd`,
then a throwaway `openshell sandbox create --gpu 1 --driver-config-json … --no-keep -- ls -l /dev/dri /dev/kfd`.

## 7. Fixes to osbox

Each fix below was made on 2026-12-08 and is uncommitted.
Line numbers are those of the tree at review time.

| # | Severity | Finding | Fix | Size |
|---|---|---|---|---|
| 1 | Low | The tree id the sandbox prints is used unvalidated in host `git diff`, `merge-tree` and `ls-tree` (`sync.sh:56`, `:80`; `pull.sh:340`, `:354`). This is unlike `now`, `c` and `merged` (`pull.sh:19`, `:349`) | `[[ "$base" =~ ^[0-9a-f]{40}$ ]] \|\| die …` after `sync.sh:56`; one bats case with a bogus id | 2 lines |
| 2 | Low | The fast-forward runs a mixed `git reset` (`pull.sh:515-528`). A file staged differently from its copy on disk loses its staged version | Skip the fast-forward when any path has both a staged and an unstaged change. The pull then takes the existing "commits kept in `refs/osbox-sync`" path. It needs a bats case and a clause in the README | 3 lines |
| 3 | Medium | Browser MCP containers run outside the egress policy; blocklists list only the host's addresses and miss redirects (`docker/.docker/mcp/catalogs/playwright.yaml:20-22`, `chrome-devtools.yaml:38-42`) | Now: add the cloud metadata address to both, and state in `openshell/README.md` that the agent may browse the open web. A range cannot be blocked, because Playwright takes a full origin and Chrome's pattern doesn't match any wildcard in a numeric host. Playwright documents its blocklist as no security boundary: it does not cover redirects. Both match an address only as written, which the README says. A DNS name, an IPv6 form, `user@` before it, or a trailing dot on a host name passes. Playwright's `host:*` doesn't match any URL without a port. The blocklist gets around that by listing each host with and without one. Leave Chrome's `--no-sandbox` (`chrome-devtools.yaml:33`) | 3 lines |
| 4 | Low | A project's openspec config chooses which of the user's stores the agent edits, synced back read-write (`openspec/plugin.sh:18`, `:51`) | Documented in the plugin README. Confirmed for OpenSpec 2.3.0: `openspec/config.yaml` has no command, hook or script (`context` and `rules` are prompt text), although `openspec context --json` runs on the host from inside the project (`:25`) | 1 line |
| 5 | Low | Docker MCP gateway listens on docker0 (`172.17.0.1:8811`, `:18811`), token only | Accept: file 0600, token generation fails closed. The gateway checks the token on every listener. It doesn't use TLS, and the open issues don't request TLS. Its internal tools (`mcp-find`, `mcp-add`, `code-mode`, `mcp-exec` and four more) are switched off with `"dynamic-tools": "disabled"` in `docker/.docker/config.json` | 1 line |

## 8. Decisions and next steps

1. Done on 2026-12-08, uncommitted: the guidance file, `diagnose`, fixes 1 to 5,
   the image verify step and `tests/openshell/real.sh`.
   The image verify step sits in the `opencode` plugin, because the core doesn't declare a tool.
2. GPU: run the probe on one machine, then build §6 with a `security-review`.
3. Browser MCP: the open web is allowed.
   `openshell/README.md` says so and lists what the blocklists don't cover.
   On a cloud machine, the real fix for the metadata address is a host `DOCKER-USER` rule
   that drops packets to `169.254.169.254`.
   It leaves the sandbox's gateway traffic untouched.
   This rule isn't in place yet.
   Local previews only would be an allowlist (`--allowed-origins`, `--allowedUrlPattern`), not researched.
4. osh: no reason to switch.
   Nothing further to take beyond §5.2.

## 9. Sources

Read: both clones in full outline.
That covers the README, agent instructions, config, gateway configs, tests and workflows.
The `src/` and `tui/` modules named above were read too.
OpenShell was read at `main`: the CLI tree, `crates/openshell-core/src/gpu.rs`,
`crates/openshell-driver-docker/src/lib.rs`, `docs/how-it-works/` and the release notes.
Also read were Docker CDI docs and release notes, `docker/sandbox-kit-spec` and NVIDIA Container Toolkit CDI docs.
The last sources are `ROCm/container-toolkit`, `intel/compute-runtime`,
the CNCF blog post of 2026-11-10 and Hacker News thread 50198675.
