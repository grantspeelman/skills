# Docker Sandbox for gps-skills

Run a coding agent (Claude Code, Codex, Copilot, ...) on this repo with
permission prompts off, inside a [Docker Sandbox](https://docs.docker.com/ai/sandboxes/):
a microVM with its own kernel, filesystem, Docker Engine and network. The
agent works in its own clone of the repo, reaches only the hosts allowlisted
for it, and pushes to GitHub with a token scoped to this repo that never
enters the VM.

What's here:

| Path | What it is |
|---|---|
| `.sandbox/gps-skills/` | A mixin kit: layers this repo's toolchain, network allowlist, git-over-HTTPS setup, a pager, dependency install and agent notes onto whichever agent you pick. |
| `.sandbox/start.sh` | Creates the sandbox the first time (kits, ports, token), attaches after that, and notices when the kits changed. Runs on your machine, and installs the repo's mise tools there too. |
| `.sandbox/gps-skills-github/` | A second mixin with the GitHub credential, for agents that don't bring their own (see [step 5](#5-start-the-sandbox)). |
| `.sandbox/gps-skills/files/setup.sh` | Runs on every sandbox start: installs the tools the repo's mise config pins, installs dependencies when the lockfiles change and starts services. |
| `.sandbox/compose.yaml` | Backing services, run on the sandbox's own Docker Engine (if this repo has any). |
| `.sandbox/smoke-test.sh` | Checks the environment works. |
| `.github/workflows/sbx-ci.yml` | Builds the kit and runs the smoke test in plain Docker, and scans the history for secrets. It doesn't run the microVM: see [What CI checks](#what-ci-checks). |

The folder is `.sandbox/`, not `.sbx/`: sbx puts `.sbx` in the agent's global
gitignore inside the sandbox, so new files under a `.sbx/` folder couldn't be
committed there.

## First run

### 1. Install sbx

**macOS** (Sonoma 14 or later, Apple silicon):

```console
brew trust docker/tap
brew install docker/tap/sbx
```

**Ubuntu 24.04 or later** (x86-64 or Arm64, KVM on):

```console
lsmod | grep kvm                # expect kvm_intel, kvm_amd, kvm_arm64 or kvm
sudo usermod -aG kvm "$USER"    # then sign out and back in, or: newgrp kvm
curl -fsSL https://get.docker.com | sudo REPO_ONLY=1 sh
sudo apt install docker-sbx
```

You don't need Docker Desktop or Docker Engine on the host. Then sign in to
Docker (it opens a browser):

```console
sbx login
```

### 2. Lock down the host-wide settings (once per machine)

These apply to every sandbox on the machine, not only this repo's.

The first `sbx` command you run (even `sbx policy ls`) asks you to choose a
network preset if none is set yet. Choose **3, Locked Down** (deny-all). If
you picked Balanced by accident, `sbx policy reset` and then choosing 3 is
safe as long as you haven't added any rules and no sandbox is running: the
reset deletes all local rules (destinations you approved at prompts
included) and restarts the daemon, which stops running sandboxes. Without
the prompt:

```console
sbx policy init deny-all
sbx settings set ssh.agentForwardingEnabled false
sbx daemon restart
```

- **deny-all** blocks all egress except what a rule or kit allows. A blocked
  HTTPS request gets an HTTP 403 from the sandbox proxy, not a connection
  error. This kit
  allows the hosts below; your agent's kit allows its model provider. If you
  already chose a preset, `init` refuses; `sbx policy ls` shows it.
  `sbx policy reset` starts over, but it **deletes every local rule you've
  added** and restarts the daemon, which stops running sandboxes.
- **SSH agent forwarding** is on by default. With it, anything in a sandbox
  can ask your host agent to sign as your key, for every host and repo that
  key reaches. This kit doesn't ask for it (v3 kits get no socket unless they
  request `ssh-agent@1`), but turn it off so no kit can. git goes over HTTPS.

**Optional: Claude remote control.** To drive the Claude agent in a sandbox
from the Claude app or claude.ai with `claude remote-control`, turn on remote
control. It's off by default, applies to every sandbox on the machine, and
only matters for the `claude` agent. It loosens the lockdown: your Claude
account can then drive the `claude` agent in any sandbox on this machine. Not
yet tried; if it doesn't take effect, `sbx daemon restart` or recreate the
sandbox:

```console
sbx settings set claude.remoteControl true
```

### 3. Move secrets out of the checkout

Clone mode protects your checkout from changes, **not from reading**. The
whole Git root is mounted read-only in the sandbox at `/run/sandbox/source`,
untracked and `.gitignore`d files included, so the agent can read a `.env`
or a key file sitting in the repo. Move real secrets somewhere outside it.

### 4. Make a GitHub token for this repo only

Create a [fine-grained token](https://github.com/settings/personal-access-tokens/new)
with **Repository access: only `grantspeelman/skills`** and:

| Permission | Access | Why |
|---|---|---|
| Contents | Read and write | `git fetch` and `git push` |
| Pull requests | Read and write | `gh pr create` and friends |
| Metadata | Read | Always included |
| Administration | **None** | With it, a prompt injection could delete the ruleset below |
| Workflows | None | Pushes that change `.github/workflows/` are rejected; push those from the host, so CI can't be rewritten from inside |

Add Issues or others as you need them, and give it an expiry. Put it in a
file outside the repo, where `start.sh` looks for it:

```console
# paste the token at the prompt; it isn't shown, and stays out of command lines and history
(umask 077; mkdir -p ~/.config/grantspeelman/skills; read -rs t; printf 'GH_TOKEN=%s\n' "$t" > ~/.config/grantspeelman/skills/gh.env; chmod 600 ~/.config/grantspeelman/skills/gh.env)
```

Or write the line `GH_TOKEN=<token>` into that file with your editor and
`chmod 600` it. Write the value bare: no quotes, no Windows line endings.

`start.sh` only checks that the file has a usable `GH_TOKEN=` line; it never
prints or passes the token. It stores a command with sbx,
`sed -n '/^GH_TOKEN=/{s///p;q;}' '<file>'` (the first such line), which sbx
runs on your machine when it
needs the token (and again every 55 minutes), so the token never appears in
a command line, a log or the sandbox. Set `SBX_GH_ENV` to use another file.

To check what a token can do, look at the token itself, not
`gh api repos/grantspeelman/skills --jq .permissions` (that shows **your** role on the repo,
`admin: true` for an owner, whatever the token allows). With the token in
`GH_TOKEN` on the host:

```console
gh api -i repos/grantspeelman/skills | grep -i github-authentication-token-expiration   # a fine-grained token shows its expiry, and no x-oauth-scopes header
gh api repos/grantspeelman/skills/hooks       # expect 403 "Resource not accessible by personal access token": no Administration
```

The token can still push to `main`, so protect it with a
[ruleset](https://github.com/grantspeelman/skills/settings/rules): target the
default branch, require a pull request, block force pushes and deletion, and
add **no bypass**. A bypass for you also covers the token, since the token acts
as you. That means every change, from the host too, lands through a PR.

If the ruleset requires status checks from an older CI (for example a dev
container workflow's `image` or `smoke` jobs), change the required checks to
this setup's job, `kit` from `.github/workflows/sbx-ci.yml`, or no PR can
merge once the old workflow is gone.

### 5. Start the sandbox

From anywhere in the repo:

```console
.sandbox/start.sh                 # claude, in a sandbox named gps-skills
.sandbox/start.sh codex           # another agent gets its own sandbox, gps-skills-codex
.sandbox/start.sh -- --model sonnet   # arguments after -- go to the agent
```

The first run creates the sandbox and stores the token for it; later runs
attach. The agent works on a private clone of this repo, at the commit you
have checked out, so commit anything you want it to see first. The first
create takes a while (agent image pull, kit build); later starts take
seconds. Built-in agents start with their own permission-skipping defaults.

On the first create, sbx asks you to approve the kits' requests: the
`github` credential (for `api.github.com` and `github.com`) and sharing your
git identity (see below; whether sbx asks for that one isn't confirmed).
Approve them, or
git push, `gh` and commit attribution won't work.

`setup.sh` runs alongside the agent, so dependencies may still be installing
for the first minute. Its log:
`sbx exec gps-skills cat /var/log/sbx-kit-startup.log`. Check the environment:

```console
sbx exec gps-skills bash -c 'cd "$WORKSPACE_DIR" && .sandbox/smoke-test.sh'
```

- **Commit identity:** the kit asks sbx (`git-identity@1`) to give the agent
  your host's `git config user.name` and `user.email`, so commits are yours.
  Nothing is stored in the repo. Sharing your identity widens what the kit
  is granted, so sbx may ask you to approve it at create time; approve it
  (whether it asks isn't confirmed; the identity itself was verified to
  arrive on 2026-11-29). If your host has no git identity, or sbx
  doesn't apply it, commits come out as `agent <agent@…docker.internal>`;
  set one inside instead (it lasts until `sbx rm`):

  ```console
  sbx exec gps-skills git config --global user.name "Your Name"
  sbx exec gps-skills git config --global user.email "you@example.com"
  ```
- **Kit changes:** `start.sh` records a hash of `.sandbox/gps-skills/` and
  `.sandbox/gps-skills-github/` when it creates the sandbox, in
  `~/.local/state/sbx-start/grantspeelman/skills/` (not in the repo or the sandbox). If the kits
  have changed since, it says so and offers to recreate the sandbox (default
  no; without a terminal it only warns). A sandbox keeps the kits it was
  created with.
- **`--reset`** recreates the sandbox. First it fetches the agent's branches
  and saves every branch with commits that aren't on `origin` as a local
  branch `sbx/<sandbox>/<branch>`, because `sbx rm` deletes the
  `sandbox-<name>` remote and its remote-tracking branches with it. A
  detached HEAD with commits on no branch (in any worktree) is branched as
  `sbx-detached-<sha>` inside first, so it's saved too. What can't be saved
  this way, uncommitted changes in any worktree and stashes, is listed, and it
  asks before going on; then `sbx rm` asks too. Afterwards the saved work is
  in local `sbx/<sandbox>/<branch>` branches and the `sandbox-<name>` remote
  is gone: review them the same way before checking one out,
  `git diff origin/HEAD sbx/<sandbox>/<branch> -- .sandbox`.
- **herdr:** under [herdr](https://herdr.dev/docs/agents/) (`HERDR_SOCKET_PATH`
  set), `start.sh` runs sbx with `HERDR_AGENT=<agent>` so herdr can tell
  which agent is running. Tried 2026-11-29: herdr showed the pane as Claude.
- **`start.sh` runs on your machine**, from your working tree. In clone mode
  the agent can only change it through a branch you fetch, but **checking
  that branch out is enough**: the next `.sandbox/start.sh` runs the agent's
  version. Review changes under `.sandbox/` (scripts and kits alike) before
  you check out or merge an agent branch:

  ```console
  git diff origin/HEAD sandbox-gps-skills/<branch> -- .sandbox
  ```

  (or look at it in a separate `git worktree` and don't run `start.sh` from
  there). The two-dot diff shows exactly what would run compared with your
  default branch, including a branch that undoes a newer fix there. If
  `origin/HEAD` isn't set in your clone, `git remote set-head origin --auto`
  sets it. `start.sh` doesn't check itself: the checked-out copy would be the
  one running the check.
- It never changes host-wide sbx settings or policy (step 2 is yours).
- **The repo's tools on your machine:** if the repo root has a mise config
  (`mise.toml`, `.mise.toml`, `.config/mise.toml`, `mise/config.toml`,
  `.mise/config.toml`, `.config/mise/config.toml` or `.tool-versions`),
  `start.sh` trusts it and runs [`mise install`](https://mise.jdx.dev), so
  the tools the sandbox uses are on your machine too. If `mise` is neither on
  your PATH nor in `~/.local/bin`, it first downloads the pinned mise
  (checksum-checked) into `~/.local/bin`, and warns if that isn't on your
  PATH. A mise you already have is used whatever its version. If any of this
  fails it warns and starts the sandbox anyway: the sandbox doesn't use
  your machine's tools. Trusting the config lets mise run what it declares
  (env, hooks, tasks) on your machine, one more reason to review `.sandbox/`
  and the mise config on an agent branch before you check it out.

#### Without the wrapper

What `start.sh` does, with the agent's name in place of `claude` and the
second `--kit` only for agents that don't bring their own GitHub credential:

```console
sbx create --name gps-skills --clone --kit ./.sandbox/gps-skills --kit ./.sandbox/gps-skills-github claude .
sbx secret set github --sandbox gps-skills --command "sed -n '/^GH_TOKEN=/{s///p;q;}' '$HOME/.config/grantspeelman/skills/gh.env'"
sbx run --name gps-skills
```

`sbx secret set github --sandbox gps-skills` without `--command` prompts for the
token instead. Either way the secret is scoped to this sandbox, takes effect
without a restart, and is deleted with the sandbox. `--clone`, `--kit` and
`--publish` only take effect at create time.

The second `--kit` adds the GitHub credential. **Leave it out for agents
whose own kit already declares one** (`start.sh` does this for you): the kit
spec says sbx must refuse two kits declaring the `github` credential (not yet
tried):

| Agent | `--kit ./.sandbox/gps-skills-github` |
|---|---|
| `claude`, `codex`, `cursor`, `devin`, `droid`, `kiro`, `shell` | Add it |
| `copilot`, `opencode`, `docker-agent` | Leave it out: they declare their own, and per the kit spec sbx must refuse both (not yet tried) |

That's from Docker's published kits on 2026-11-26, and it can change. To
check an agent yourself, look for a `credential@1` entry with
`service: github` in its descriptor:

```console
sbx kit inspect docker.io/sbx/<agent>:latest --format yaml
```

## Day to day

| Task | Command |
|---|---|
| Start or re-attach | `.sandbox/start.sh` (or `sbx run --name gps-skills`) |
| Recreate, keeping unpushed branches | `.sandbox/start.sh --reset` |
| A shell inside | `sbx exec -it gps-skills bash` |
| Stop / start | `sbx stop gps-skills` / `.sandbox/start.sh` |
| See the agent's branches | `git fetch sandbox-gps-skills`, then `git log sandbox-gps-skills/<branch>` |
| Check what it changed under `.sandbox/` | `git diff origin/HEAD sandbox-gps-skills/<branch> -- .sandbox` |
| Bring one over (after that check) | `git checkout -b <branch> sandbox-gps-skills/<branch>` |
| What it reached, what was blocked | `sbx policy log` |

Ask the agent to create a branch before it edits. A local sandbox stops on
its own shortly after its last session ends, and fetching (and published
ports) work only while it runs: start it with `.sandbox/start.sh` (or any
`sbx exec`) first. The agent can also push its branch to `origin` and open a
PR itself, using the token.

To push the agent's work yourself, fetch it into your normal checkout, the one
your own GitHub login works in, and push from there or with `gh`. A fresh
clone made only for the sandbox has no GitHub login, so `git push` from it
stops to ask for a username.

**git push over HTTPS** goes through the proxy: the `gps-skills-github` kit's
`credential@1` entry has it put the token on requests to `github.com` and
`api.github.com` as `Authorization: Bearer <token>`, the form Docker's own
`gh` kit uses (sbx ignores the spec's basic-auth `scheme` in v3 kits). git's
credential helper only supplies the placeholder. Verified 2026-11-29 with sbx
v0.54.1 on the `claude` workload with both kits: `git push` and `gh api`
from inside worked with a fine-grained token. With an agent that brings its
own `github` credential, that kit decides which hosts get the token. If a push
ever fails, `git fetch sandbox-<name>` and push from your normal checkout.

## Ports

This repo has no dev servers, so the `sbx create` line publishes nothing.
If you add one, add `--publish <port>` to that line.

`--publish <port>` binds `127.0.0.1` on the host (tcp4) on a port the OS
picks, so only your machine can reach it. Find the mapping, which changes on
every start:

```console
sbx port ls gps-skills
```

Add or remove one on a running sandbox (`--publish` on `run` is ignored once
the sandbox exists):

```console
sbx port publish gps-skills 8080          # OS-assigned host port
sbx port publish gps-skills 8080:8080     # fixed host port
sbx port unpublish gps-skills 8080
```

A dev server must listen on all interfaces inside the sandbox, `0.0.0.0` (or
`[::]` for IPv4 and IPv6), not `127.0.0.1`, or the published port gets
nothing. **The localhost catch:** the default publish is IPv4 only. If a
host client resolves `localhost` to `::1`, it finds nothing there; open
`http://127.0.0.1:<port>/` instead. To publish both families, use
`--publish <port>/tcp`, and bind the server to `[::]` so IPv6 clients get an
answer rather than a reset.

## Network policy

With `deny-all`, the sandbox reaches only what the agent's kit and this kit
allow. This kit allows:

- `github.com`, `api.github.com`, `codeload.github.com` (port 443 only, so no
  SSH)
- `http-intake.logs.us5.datadoghq.com` (port 443), where Claude Code sends its
  telemetry logs. Allowing it lets that telemetry out; blocking it is
  harmless, as Claude drops the logs (it may back off for a few minutes or
  keep retrying, so `sbx policy log` can be noisy). To stop the traffic
  instead, set `DISABLE_TELEMETRY=1` (or
  `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`) in `env` in
  `~/.claude/settings.json` inside the sandbox; that's lost when the sandbox
  is recreated. To make it last, add a `disableTelemetry` arg with
  `env: DISABLE_TELEMETRY` to the kit (see the setup-sbx skill).
- `release-assets.githubusercontent.com` (port 443), where `github.com`
  redirects release downloads: `setup.sh`'s `mise install` fetches
  ShellCheck and gitleaks from there. `mise.lock` holds the download URLs,
  so mise needs no API or version lookups.

Nothing else: the repo has no packages to fetch.

If something is blocked (`sbx policy log` shows it), widen the policy:

```console
sbx policy allow network --sandbox gps-skills registry.example.com   # this sandbox only
sbx policy allow network registry.example.com                          # every sandbox
```

Or add the host to `runtime.allow` in `.sandbox/gps-skills/gps-skills.yaml`, so
it's reviewed and shared with the repo; that takes a new sandbox. Rules scoped
to a sandbox go when it's removed. A deny rule beats any allow, a kit's
included. Hostname rules match the name a connection gives (TLS SNI or HTTP
`Host`), so a denied host sharing an IP with an allowed one can still be
reached.

## Remove or reset

| Command | What it deletes |
|---|---|
| `sbx rm gps-skills` | The VM and everything in it: the clone with **any unpushed or unfetched work**, installed dependencies, service containers and their data, the `sandbox-gps-skills` remote on the host, policy rules and secrets scoped to it. Your checkout is untouched. |
| `sbx reset` | **Everything sbx has**: every sandbox, the image cache, all local policy rules (the deny-all preset included), all stored secrets (unless `--preserve-secrets`), and your sign-in. |

To recreate with a changed kit, run `.sandbox/start.sh --reset`: it saves the
agent's unpushed branches as local `sbx/<sandbox>/<branch>` branches before
`sbx rm` (see [step 5](#5-start-the-sandbox)). By hand, `git fetch
sandbox-gps-skills` and branch off anything you want to keep before `sbx rm`: the
remote's branches go with it. A sandbox keeps the kit it was created with.

## Security notes

- **The agent can read your whole checkout**, untracked and ignored files
  included (step 3). It can't write to it: its changes reach you only when you
  fetch or check them out. Review the agent's branches like a PR from a
  stranger, especially build files, `.github/workflows/` and agent config
  (`.claude/`, `.codex/`), before running them on the host.
- **The agent has sudo inside the VM.** The VM boundary is the control, not
  users inside it. Anything it installs stays in the sandbox.
- **Kit install hooks run as root** inside the VM, and `.sandbox/start.sh`
  runs on your machine. Review changes to `.sandbox/` like any code that runs
  with privilege, before you check out or merge an agent branch (step 5).
- **stdio MCP servers run on the host**, outside the VM, if you register any
  with `sbx mcp add`. Only add servers you'd trust on the host.
- **`claude.remoteControl`**, if turned on (step 2), lets your Claude account
  drive the `claude` agent in any sandbox on this machine.
- **Network rules match hostnames**, not IPs (above). If your organization
  sets a sandbox policy, kit and local rules can't go beyond it.
- **`--kit` is experimental** in sbx, as are `sbx kit` commands; flags and
  formats may change between releases.
- **Not tried yet:** `start.sh --reset` against real sbx, `start.sh` on
  macOS (bash 3.2), `sbx kit validate --offline`, `claude.remoteControl`, and
  an agent that brings its own `github` credential combined with the `-github`
  kit.

## What the setup-sbx template has been tested with

The template, live on the gps-skills repo on 2026-11-29 (sbx
v0.54.1, Linux host, `claude` workload with both kits):
the kits compose, the smoke test passes inside the VM, `SSH_AUTH_SOCK` is
unset, `example.com` is blocked (403 from the proxy), Claude logs in and
works under deny-all, `git push` and `gh api` work with a fine-grained token,
and `git fetch sandbox-<name>` brings the work back. `.sandbox/start.sh`
worked end to end: it created the sandbox with both kits, stored the token
from `gh.env` through `--command` and attached Claude; the smoke test then
passed with `git identity set` (so `git-identity@1` works from the mixin);
and under herdr the pane showed as Claude with `HERDR_AGENT` set. Not tried
yet: `start.sh --reset` against real sbx, `start.sh` on macOS (bash 3.2),
`sbx kit validate --offline`, and copilot (or another agent with its own
`github` credential) together with the `-github` kit.

## What CI checks

`.github/workflows/sbx-ci.yml` installs the repo's mise tools with
`jdx/mise-action` (and checks with `mise lock --check` that `mise.lock`
covers every platform), builds the kit with Docker Buildx (which
validates the descriptor), copies its overlay onto Docker's published shell
workload, runs `.sandbox/smoke-test.sh` in plain Docker, and scans the full
history with gitleaks. **It doesn't exercise the microVM**: no network
policy, credential proxy, SSH-agent or services checks. GitHub's Linux
runners have KVM, but sbx needs a Docker sign-in and Docker doesn't document
local sandboxes there. `sbx kit validate --offline` is documented as needing
neither the daemon nor a sign-in, but sbx v0.54.1 refused this kit without
them ("is a v3 source kit and this load path has no kit builder
configured"), so CI doesn't run it either. Run these on your machine:

```console
sbx kit validate ./.sandbox/gps-skills
sbx kit validate ./.sandbox/gps-skills-github
```

and the smoke test above, which checks the boundary when run inside a sandbox.

## Project toolchain

Whatever the project, the overlay adds a `pager` command that runs the
workload's `less`, since Debian's git runs `pager` and Docker's agent
workloads have none.

Tools the repo pins with [mise](https://mise.jdx.dev) live in its mise
config (`mise.toml`) and `mise.lock`, which records each tool's download URL
and checksum for every platform; mise checks each download against it. One
set of pins serves the sandbox, your machine (`start.sh`) and CI. Apart from
the pager, the kit's overlay carries only mise itself, pinned by version and
checksum in the dockerfile and in `start.sh` (keep the two in step). sbx
builds the kit without the rest of the repo, so the tools are installed when
the sandbox starts: `setup.sh` runs `mise install` and links mise's shims
into `~/.local/bin`, which Docker's agent workloads put first on PATH (a kit
can't change PATH). The hosts the tools download from must be in the kit's
network policy. To bump a tool, change its version in `mise.toml`, run
`mise lock`, and commit both files; a running sandbox picks it up on its next
start, or when you run `setup.sh`.

This repo's `mise.toml` pins two tools (aqua backends), and the claude.ai
cloud sessions' SessionStart hook (`.claude/hooks/session-start.sh`)
installs the same ones:

| Tool | Why |
|---|---|
| ShellCheck | Lints the skills' bash scripts; the smoke test and CI run it |
| gitleaks | Scans commits for secrets before they're pushed; CI scans the full history too |

Their versions are in [`mise.toml`](../mise.toml).

Everything else (bash, git, gh, Python for scripts) comes from the agent's
workload. The mise pin itself (version and per-platform checksums from the
release's `SHASUMS256.txt`) is in `.sandbox/gps-skills/gps-skills.dockerfile`,
`.sandbox/start.sh` and `.claude/hooks/session-start.sh`, and its version in
the `jdx/mise-action` step of `.github/workflows/sbx-ci.yml` and
`.github/workflows/skills.yml`; change them together.
