---
name: setup-sbx
description: >-
  Set up Docker Sandboxes (sbx) on the current repo, for running any coding
  agent (Claude Code, Codex, ...) with permission prompts off in a microVM: a
  repo-local mixin kit with the repo's toolchain, a deny-by-default network
  allowlist, git over HTTPS with a repo-scoped token held by the sbx proxy,
  dependency install and services on every start, published dev-server
  ports, a smoke test and CI.
disable-model-invocation: true
argument-hint: "[project-slug]"
---

# Set up Docker Sandboxes

Add a [Docker Sandboxes](https://docs.docker.com/ai/sandboxes/) setup to the
repo you're in, built from the template in `template/` beside this file, and
tailor it so the repo's own build, test and lint commands work inside a
sandbox. The template is generic. Your job is to keep its security posture as
it is and add what this repo needs. To run this skill from inside a
throwaway sandbox on a repo that has no setup yet, see
[setting-up-a-new-repo.md](setting-up-a-new-repo.md) beside this file.

sbx changes fast. Before writing any kit field, CLI flag or policy syntax that
isn't already in the template, read it in the current docs, not from memory.
Every docs page has a Markdown form: drop the trailing slash and add `.md`
(for example <https://docs.docker.com/ai/sandboxes/customize/author.md>),
which you can fetch with your web tool or `curl`. The kit format is specified in
<https://github.com/docker/sandbox-kit-spec/blob/main/docs/spec/SPEC-v3.md>
and its `capabilities/` pages. If the docs contradict the template, stop and
tell the user before building.

## What the template gives you

Everything lives under `.sandbox/`, never `.sbx/`: sbx puts `.sbx` in the
agent's global gitignore inside the sandbox, so new files under a `.sbx/`
folder can't be committed there.

- `.sandbox/<slug>/`: a v3 **mixin kit** (`<slug>.yaml` descriptor,
  `<slug>.dockerfile` overlay with a pinned, checksummed
  [mise](https://mise.jdx.dev), `files/` scripts). It layers onto whichever
  agent workload the user picks at create time (`claude`, `codex`, ...), so
  nothing is tied to one agent. It declares:
  - `network-policy@1` runtime allow rules for this repo's hosts only
    (GitHub on 443 to start with). Agent and model-provider hosts come from
    the agent's own kit; the one exception is Claude Code's telemetry host,
    if the user chooses to allow it.
  - `lifecycle@1`: an install hook (root, once) that sends GitHub git traffic
    over HTTPS with a fallback credential helper returning the placeholder,
    and a startup hook (every start) running `setup.sh`.
  - `git-identity@1` (optional): sbx gives the agent the host's git
    `user.name` and `user.email`, so commits are the user's and no identity is
    written into the repo. Without one on the host, commits come out as
    `agent <agent@…docker.internal>`; the README gives the `sbx exec … git
    config --global` fallback, and the smoke test fails inside a sandbox
    with no identity. Verified working from the mixin on 2026-11-29.
  - `agent-context@1` notes telling the agent how the sandbox works.

  Its overlay always adds a `pager` command (`files/pager`) that runs the
  workload's `less`: Debian's git runs `pager`, which Docker's agent
  workloads lack, so without it `git branch` fails with "cannot run pager".
- `.sandbox/<slug>-github/`: a declaration-only mixin with `credential@1` for the
  `github` service (optional), so the host proxy puts the token from `sbx
  secret set github` on requests to `github.com` and `api.github.com` and the
  sandbox sees only a placeholder in `GH_TOKEN`. It's separate because some
  agents' own kits (copilot, opencode, docker-agent as of 2026-11-26) declare
  a `github` credential, and two kits declaring the same service and phase
  can't be combined. The README adds it only for agents that don't, and says
  how to check an agent's descriptor with `sbx kit inspect`.
- `.sandbox/<slug>/files/setup.sh`: `mise install` for the tools the repo's
  mise config pins (when it has one), with mise's shims linked into
  `~/.local/bin`, which Docker's agent workloads put first on PATH;
  idempotent dependency install keyed on a lockfile hash; and `docker
  compose up --wait` for `.sandbox/compose.yaml`.
- `.sandbox/compose.yaml`: backing services on the sandbox's private Docker
  Engine.
- `.sandbox/smoke-test.sh`: checks the overlay, git over HTTPS, the pager
  (the kit's `pager` and git's pager run), the git identity, `setup.sh` and
  its idempotence, the mise tools (installed and on PATH), the project, and
  (inside a sandbox) no SSH agent, a blocked non-allowlisted host (the proxy
  answers 403) and running services.
- `.sandbox/start.sh`: the host-side wrapper the README leads with.
  `.sandbox/start.sh [--reset] [agent] [-- agent args]` creates the sandbox
  the first time (`--clone`, both kits or only the main one for agents that
  bring their own GitHub credential, `--publish` for each port), stores the
  token with `sbx secret set github --sandbox <name> --command "sed -n
  's/^GH_TOKEN=//p' <file>"` reading `~/.config/<owner>/<repo>/gh.env` (the
  token itself never reaches argv), attaches with `sbx run`, warns when the
  kits changed since create, and with `--reset` saves the agent's unpushed
  branches (detached HEADs included) as local `sbx/<name>/<branch>` branches
  before `sbx rm`, and lists uncommitted changes and stashes it can't save.
  When the repo root has a mise config it also trusts it and runs `mise
  install` on the host, first downloading the pinned mise into
  `~/.local/bin` if there's no mise on PATH or there; a failure there only
  warns. It never
  changes host-wide sbx settings, and is written for macOS's bash 3.2 as well
  as Linux. Run end to end on Linux with sbx v0.54.1 on 2026-11-29 (create,
  token via `--command`, attach, herdr); not yet run on bash 3.2 or with
  `--reset` against real sbx.
- `.sandbox/README.md`: first run, day-to-day use, ports, policy, removal and
  security notes.
- `.github/workflows/sbx-ci.yml`: installs the repo's mise tools with
  `jdx/mise-action` (the same mise pin), checks `mise.lock` with `mise lock
  --check`, builds the kit with Buildx (validating the descriptor), runs the
  smoke test on Docker's shell workload with the overlay copied on, and
  scans the full history with gitleaks from the repo's mise config. Actions
  are pinned to commit SHAs.

Leave these properties alone unless the user asks you to change them:

- Clone mode (`--clone`) is the default; the README never suggests a direct
  mount.
- Egress is deny-by-default (the README has the user set `sbx policy init
  deny-all` host-wide), and the kit opens only what the repo needs, with
  ports stated so `github.com` isn't reachable on 22.
- SSH agent forwarding is off host-wide, and the kit never requests
  `ssh-agent@1`. git reaches GitHub over HTTPS only, SSH remotes rewritten.
- The GitHub token is stored with `sbx secret set github --sandbox <slug>`,
  so the real value stays on the host and other sandboxes don't get it. It's
  a fine-grained token for this repo only, with no Administration, and
  `main` has a ruleset with no bypass.
- Services run on the sandbox's own Docker Engine, never privileged, never
  with a host Docker socket.
- Every download is pinned and SHA-256 checked: mise by the checksums in the
  dockerfile and `start.sh`, the repo's tools by `mise.lock`.
- Startup hooks are safe to run repeatedly and concurrently.

## Steps

### 1. Check where you are

- Work from the repo root (`git rev-parse --show-toplevel`).
- The project slug is `$ARGUMENTS` if given (in Codex, a slug the user typed
  after the skill name). Otherwise derive it from the repo name: lowercase,
  anything other than `a-z0-9-` replaced by `-`, leading and trailing `-`
  dropped. It names the sandbox and the kit, so it must be 2-63 characters.
- If `.sandbox/` or `.github/workflows/sbx-ci.yml` already exist, stop and show
  the user what's there. Ask whether to replace, merge into, or leave each
  one. Don't overwrite on your own. An existing `.devcontainer/` isn't in the
  way; read it in the survey, and leave it unless the user says otherwise.

### 2. Survey the repo

Find out what a developer needs to build, test, lint and run this repo. Read,
don't guess:

- Version files: `.tool-versions`, `mise.toml`, `.nvmrc`, `.node-version`,
  `.python-version`, `.ruby-version`, `go.mod`, `rust-toolchain(.toml)`,
  `.java-version`, `global.json`, `package.json` `engines` / `packageManager`.
- Manifests and lockfiles: `package-lock.json`, `pnpm-lock.yaml`, `yarn.lock`,
  `bun.lockb`, `pyproject.toml`, `uv.lock`, `poetry.lock`, `requirements*.txt`,
  `Gemfile.lock`, `Cargo.lock`, `composer.lock`, `pom.xml`, `build.gradle*`,
  `mix.lock`, `*.csproj`.
- Existing CI workflows: their `setup-*` actions give versions, and their steps
  show the system packages and the real build/test commands.
- Existing `Dockerfile` / `docker-compose*.yml` / `.devcontainer/`: backing
  services (Postgres, Redis, MySQL, etc.) and their versions.
- `Makefile`, `justfile`, `Taskfile.yml`, `package.json` scripts, `bin/setup`,
  `README` / `CONTRIBUTING` setup sections: system libraries (`libpq-dev`,
  `build-essential`, `libvips` …) and CLIs (`terraform`, `kubectl`, `aws` …).
- The git remote: if it isn't GitHub, the git-over-HTTPS setup, the
  allowlist, the token section and the workflow need adapting (step 4).
- Ports the dev servers listen on: port flags in `package.json` scripts or a
  `Procfile`, `PORT=` in `.env.example` / `.env.sample`, server config, and
  otherwise the framework's default (Rails 3000, Next 3000, Vite 5173, Django
  8000, Phoenix 4000, Flask 5000 …). Only servers a developer opens from the
  host; not backing services. Also note how each server chooses its bind
  address (a `--host` flag, a `HOST` env var, a config key).
- Hosts the repo reaches while building, testing and running: package
  registries (`registry.npmjs.org`, `pypi.org` + `files.pythonhosted.org`,
  `rubygems.org`, `proxy.golang.org` + `sum.golang.org` +
  `storage.googleapis.com`, `crates.io` + `static.crates.io` + `index.crates.io` …),
  private registries, Docker Hub for services (`registry-1.docker.io`,
  `auth.docker.io`, `production.cloudflare.docker.com`), and any API the
  tests call.

Then tell the user what you found in a short list: runtimes with versions,
package managers, system packages, services, extra CLIs, the hosts you'll
allowlist and why, the ports you'll publish and where each came from, and the
commands you'll use to prove it works. Ask about anything ambiguous (two Node
versions, a service only some developers run, a host you're unsure of)
before building.

Also ask what to do about Claude Code's telemetry. Skip the question (and
leave it blocked) if they won't run the `claude` workload, or use Claude
through Bedrock or Vertex, which don't send it. Otherwise Claude Code posts
telemetry logs to `http-intake.logs.us5.datadoghq.com:443`, which deny-all
blocks, so it shows up again and again in `sbx policy log`. The choices:

- **Leave it blocked** (the default): harmless, as Claude drops the logs,
  but it may back off for a few minutes or keep retrying, so the policy log
  can be noisy.
- **Allow** the host, so the telemetry goes out.
- **Disable** the telemetry, so Claude doesn't send it at all. This turns
  off all of Claude Code's telemetry (feature flags included), not only this
  host. The kit exports the variable to whichever agent runs, which is
  harmless to the others.

### 3. Render the template

```bash
<this skill's dir>/scripts/render.sh "$(git rev-parse --show-toplevel)" <slug>
```

It copies the template, fills in the slug (in paths too: the kit lands in
`.sandbox/<slug>/`) and the repo's `owner/name` from its `origin` remote (the
slug if there's no remote). That value goes into the README's token and
ruleset section and the agent notes. When there's no remote, or the remote
isn't a plain GitHub `owner/name` (a GitLab subgroup renders as `sub/proj`),
fix those by hand in step 4. If it exits 3 it has listed the files that
already exist and written nothing; go back to step 1's question for those.
Use the files the user chose to merge into as references, and render the rest
by hand from `template/`.

The rendered files carry markers to replace (and remove once used):

| Marker | File | What goes there |
|---|---|---|
| `# __PROJECT_TOOLCHAIN__` | `.sandbox/<slug>/<slug>.dockerfile` | What the workload lacks and mise can't install (step 4) |
| `# __PROJECT_NETWORK__` | `.sandbox/<slug>/<slug>.yaml` | `runtime.allow` hosts from the survey, one comment each |
| `# __PROJECT_PORTS__` | `.sandbox/<slug>/<slug>.yaml` (top level) | An `args:` block exporting the dev server's bind address and/or `DISABLE_TELEMETRY`, or nothing |
| `# __PROJECT_PORTS__` | `.sandbox/start.sh` (above `publish_ports=()`) | The ports, e.g. `publish_ports=(3000 5173)`; with none, a "no dev servers" comment |
| `__PROJECT_PORTS__` | `.sandbox/<slug>/<slug>.yaml` (agent notes), `.sandbox/README.md` (`sbx create` line) | How the agent starts dev servers; `--publish <port>` flags |
| `# __PROJECT_SETUP__` | `.sandbox/<slug>/files/setup.sh` | `deps_lockfiles`, `deps_ready`, `deps_install`, local `.env` |
| `# __PROJECT_SERVICES__` | `.sandbox/compose.yaml` | Backing services |
| `# __PROJECT_SMOKE_TESTS__` | `.sandbox/smoke-test.sh` | Checks that the project builds/tests inside |
| `__PROJECT_PORTS_DOCS__`, `__PROJECT_NETWORK_DOCS__`, `__PROJECT_TOOLCHAIN_DOCS__` | `.sandbox/README.md` | What was added for this repo |

No marker may survive: `grep -rn '__PROJECT' .sandbox .github/workflows/sbx-ci.yml`
must come back empty.

### 4. Tailor it

**Tools mise can install go in the repo's mise config, not the dockerfile.**
sbx builds the kit with only `.sandbox/<slug>/` as context, so the overlay
carries just mise, and `setup.sh` runs `mise install` from the repo's config
on every start. That gives the sandbox, the host (`start.sh`) and CI one set
of pins. Runtimes (Node, Python, Go, Ruby, Java …) and CLIs published as
GitHub releases (prefer `aqua:` backends, which verify downloads) belong
there. If the repo already has a mise config, use it; otherwise create
`mise.toml` with the user's agreement. **CI's secret scan needs gitleaks
pinned in the mise config** (`"aqua:gitleaks/gitleaks" = "<version>"`) and
fails without it, so always propose a mise config with gitleaks in it, even
for a repo that pins nothing else.
Give it a lockfile covering every platform that runs the tools, and make
installs use it:

```toml
[settings]
lockfile = true
lockfile_platforms = ["linux-x64", "linux-arm64", "macos-x64", "macos-arm64"]

[tool_config]
locked = true   # installs take URLs and checksums from mise.lock only
```

Then run `mise lock` (it records each tool's URL and checksum per platform;
it needs the GitHub API for GitHub-hosted tools) and `mise lock --check`,
and commit `mise.toml` with `mise.lock`. Never write a lockfile entry by
hand. With the lockfile, `mise install` needs only the download hosts; add
them to the network policy (below). Without one it also looks up versions
on `mise-versions.jdx.dev` and the GitHub API.

**Toolchain (`# __PROJECT_TOOLCHAIN__`).** For what mise can't install
(system libraries, tools with no mise backend), the overlay lands on the
agent's workload. Docker's published workloads (`sbx/shell`, `sbx/claude`,
`sbx/codex`) are Debian-based, and their package lists show bash, git, gh,
curl, jq, Python (pip, uv), make and Docker, not Node or Go. Every runtime
the repo uses that isn't in that list, and anything the repo needs a
specific version of, has to come from mise or the overlay, since the
workload's versions aren't yours to rely on. For the overlay, follow the
dockerfile's own rules:

- Fetch the official release, pinned with `ARG <TOOL>_VERSION` and a
  `<TOOL>_SHA256_AMD64`/`_ARM64` pair, selected on `TARGETARCH` and verified
  with `sha256sum -c`. Take checksums from the project's published checksum
  file (`SHASUMS256.txt`, `checksums.txt`, a GitHub release asset digest) or
  by downloading and hashing both architectures. **Never write a checksum you
  didn't get from a real download or a published file.** If you can't reach
  the network, leave a clearly failing placeholder and tell the user.
- Install under `/out/opt/<tool>-<version>` or `/out/usr/local`, with
  symlinks in `/out/usr/local/bin`. SPEC-v3 §10 says a mixin's `ENV` (and
  `PATH` additions) merge into the composed image, but that's untested in
  sbx; for environment, prefer `args` with `env:`, which is explicit and
  whose value can be changed per sandbox at create (though not unset).
- Prefer static binaries; a dynamic one links against the workload's
  libraries, so the CI smoke test must run it.
- Don't add `provides` for tools the workload may also provide (`node`,
  `python`): two kits providing one name refuse to compose.
- System packages from apt need root at create: add an install hook
  (`user: "0"`, `-o DPkg::Lock::Timeout=120`) and put the mirror hosts in
  `install.allow`, not `runtime.allow`. Prefer the overlay when you can.
- Put a one-line "why" comment on each addition.

**Network (`# __PROJECT_NETWORK__`).** Add the survey's hosts as
`host:443` entries (or the port the service uses), one comment each.
Include where the mise tools download from, as `mise.lock`'s `url`s show:
`github.com` release downloads redirect to
`release-assets.githubusercontent.com`, and runtimes come from their own
hosts (`nodejs.org`, …); follow redirects with `curl -sI` to check. Nothing
broader than the repo needs: no `*`, no agent or model-provider hosts (the one
exception is Claude Code's telemetry host, if the user chose to allow it; see
below). If `.sandbox/compose.yaml` has services, add the Docker Hub hosts (or
the services' registry). Replace `__PROJECT_NETWORK_DOCS__` with the same list
as bullets.

**Ports.** For each dev-server port from the survey, put `--publish <port>`
in the README's `sbx create` line (replace `__PROJECT_PORTS__`; with no
ports, remove the marker), and the same ports in `start.sh`'s
`publish_ports=(...)` (replace the `# __PROJECT_PORTS__` line above it). No host port and no address: sbx then binds
`127.0.0.1` on an OS-assigned port. Make each server listen on `0.0.0.0` (or
`[::]`) inside the sandbox:

- If it reads an env var for its bind address, export it from the kit with
  an arg in place of `# __PROJECT_PORTS__` (one `args:` block in all: if the
  user chose to disable Claude Code's telemetry, `disableTelemetry` goes in
  it too; see below):

  ```yaml
  args:
    devServerHost:
      default: "0.0.0.0"
      description: Address dev servers bind inside the sandbox
      env: HOST
  ```

- Otherwise, write the flag (`--host 0.0.0.0`, `-b 0.0.0.0`) into the agent
  note that replaces `__PROJECT_PORTS__` in the descriptor, and say it in the
  README. Don't change the repo's own scripts unless the user agrees.

Replace the agent note with one line naming the dev command, its port and
how it binds. Replace `__PROJECT_PORTS_DOCS__` with a table of each port,
what serves it and where the port came from. With no dev servers, remove the
agent note and say "This repo has no dev servers" in the README.

**Claude Code telemetry.** Apply the user's answer from step 2:

- **Leave it blocked** (the default): nothing to add. Optionally, under the
  README's Network policy list, note that 403s for
  `http-intake.logs.us5.datadoghq.com` in `sbx policy log` are Claude Code's
  telemetry and expected.
- **Allow**: add `http-intake.logs.us5.datadoghq.com:443` to `runtime.allow`
  with a comment saying it's Claude Code's telemetry. In the descriptor's
  header, add "except Claude Code's telemetry host (see the network policy
  below)" to the sentence ending "not from here." (it's split across two
  lines). Add a bullet for it to the list that replaces
  `__PROJECT_NETWORK_DOCS__`: what it is, that allowing it lets the telemetry
  out, that blocking it is harmless, and how to disable it instead (add the
  `disableTelemetry` kit arg described below, or set `env` in
  `~/.claude/settings.json` inside the sandbox, which is lost when the
  sandbox is recreated). This repo's own `.sandbox/` is an example.
- **Disable**: Claude Code skips the telemetry when `DISABLE_TELEMETRY` or
  `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC` is set to a non-empty value
  (`DO_NOT_TRACK` must be `1`/`true`). The workload's entrypoint starts
  `claude`, so a shell export inside the sandbox doesn't reach it, and
  `~/.claude/settings.json` inside the sandbox is lost when it's recreated;
  export it from the kit with an arg instead. Put it in the one top-level
  `args:` block that replaces `# __PROJECT_PORTS__`, beside `devServerHost`
  if Ports added it (never a second `args:` key):

  ```yaml
  args:
    disableTelemetry:
      default: "1"
      description: >-
        Stop Claude Code sending telemetry from the sandbox (any non-empty
        value disables it; set "" to re-enable)
      env: DISABLE_TELEMETRY
  ```

  Overriding the arg to `0` or `false` does not re-enable the telemetry;
  only an empty string does. Under the README's Network policy list, say
  that the kit sets `DISABLE_TELEMETRY=1` so Claude Code sends no telemetry,
  that this is why `http-intake.logs.us5.datadoghq.com` isn't allowlisted,
  and that setting the arg to an empty string turns it back on.

**Dependencies (`# __PROJECT_SETUP__`).** Set `deps_lockfiles` to the
lockfiles, `deps_ready` to a cheap presence check of the install output, and
`deps_install` to the lockfile-respecting command (`npm ci`, `pnpm install
--frozen-lockfile`, `bundle install`, `uv sync --frozen`, `go mod download`
…). It runs as the agent user on every start, alongside the agent, so: no
root (that's the toolchain's job), no prompts, nothing that breaks if run
twice or at the same time as the agent's own install (the script holds a
lock and skips when the lockfile hash matches the last good install). The
clone holds tracked files only, so if the repo needs a `.env` to build or
test, create it here from a tracked example with obviously-local values, and
only when it doesn't exist.

**Services (`# __PROJECT_SERVICES__`).** Add backing services as compose
services: image pinned to the version the repo uses, with an `@sha256:`
digest you fetched from the registry, a `healthcheck`, a named volume, ports
published on `127.0.0.1` only, obviously-local credentials
(`postgres`/`postgres`). Never `privileged`, never a Docker socket mount.
Put the env vars the app reads (`DATABASE_URL`) where the app gets them: the
`.env` that setup creates, or the README. With no services, delete
`.sandbox/compose.yaml`.

**Smoke test (`# __PROJECT_SMOKE_TESTS__`).** Add a few checks that prove the
environment fits the repo: exact versions of pinned tools, dependencies
installed, the build or a fast test target passes, each service answers
(inside `in_sandbox` only; CI has no Docker Engine in the container). Keep it
under a minute or two; pick a quick target over the full suite.

**`start.sh`.** Leave it as rendered apart from the ports. The token path
comes from `__PROJECT_REPO__` (`~/.config/<owner>/<repo>/gh.env`); if the
remote wasn't a plain GitHub `owner/name`, fix `repo_id=` by hand. If the
user runs an agent whose own kit declares a `github` credential and it
isn't in `own_github_agents` (check with `sbx kit inspect`), add it there.

**README (`__PROJECT_TOOLCHAIN_DOCS__`).** List the tools the mise config
pins and what the overlay adds, each with its version, and how to bump
them: a mise tool by changing `mise.toml` and running `mise lock`; an
overlay download by changing the version and both checksums together. The
mise pin (`MISE_VERSION` and its checksums, from the release's
`SHASUMS256.txt`) is in the dockerfile and `start.sh`, and its version in
the workflow's `jdx/mise-action` step; bump them together.

**Not on GitHub.** The install hook, credential helper, the `<slug>-github`
kit, allowlist, token section and workflow are GitHub-specific. sbx's
built-in `github` secret covers GitHub only; for another host, read the credentials docs for
`credential@1` or `sbx secret set-custom`, point the git setup at the host's
HTTPS URL, and ask the user how the sandbox should push. Convert or drop the
workflow to match the repo's CI, and ask the user which.

Keep the actions pinned to commit SHAs. To bump one, resolve the tag with
`git ls-remote --tags https://github.com/<owner>/<action>` and write the SHA
with the tag as a comment.

### 5. Write the README

The template's `.sandbox/README.md` already covers the first run in order
(install sbx on macOS and Ubuntu, `sbx login`, `sbx policy init deny-all`,
SSH forwarding off, the optional `sbx settings set claude.remoteControl
true`, moving secrets out of the checkout, the token and
ruleset, then `sbx create --clone --kit --publish` (with the `-github` kit
for agents that need it), `sbx secret set github
--sandbox`, `sbx run --name`), day-to-day use (fetching `sandbox-<slug>`
branches), ports (`sbx port ls/publish/unpublish`, the bind address and
localhost catch), widening the policy, `sbx rm` versus `sbx reset`, the
security notes and what CI does and doesn't check. Fill the markers, keep the
rest, and adjust anything the survey makes wrong for this repo. Keep the
"What the setup-sbx template has been tested with" section as it is: it
records the template's own live test, not this repo's.

If the repo has a branch ruleset or protection that requires status checks
from its old CI (for example a dev container workflow's `image` or `smoke`
jobs), tell the user to change the required checks to this workflow's job,
`kit`, once it has run; otherwise PRs can't merge after the old workflow is
removed. Don't change the ruleset yourself.

### 6. Verify

Run what the environment allows, in this order, and report each result:

1. `bash -n` on every script (`.sandbox/start.sh`, `.sandbox/smoke-test.sh`,
   `.sandbox/<slug>/files/*`),
   `shellcheck` if installed, and a YAML parse of both descriptors, the compose
   file and workflow (`actionlint` on the workflow if installed). The marker
   grep from step 3. `mise lock --check` and `mise install` if the repo has
   a mise config.
2. `sbx kit validate` on `./.sandbox/<slug>` and `./.sandbox/<slug>-github` if sbx is
   installed and signed in. The
   docs say `--offline` needs neither the daemon nor a sign-in, but sbx
   v0.54.1 without them refused a v3 source kit ("this load path has no kit
   builder configured"), so don't count an offline failure of that kind
   against the kit; say what you saw.
3. `docker buildx build -f .sandbox/<slug>/<slug>.yaml .sandbox/<slug>`, and the same
   for `<slug>-github` (validates the descriptors), then the workflow's overlay build and smoke test, if Docker is
   available.
4. If sbx and KVM (or macOS virtualization) are available: create the
   sandbox as the README says, run the smoke test with `sbx exec`, and reach
   each published dev-server port from the host with
   `curl http://127.0.0.1:<host port>/` using `sbx port ls`. Don't store a
   token or push anything without the user's go-ahead.

If a step can't run, say plainly which and why, and that CI is the first
real build. Don't claim it works when it hasn't been built.

### 7. Hand over

Summarise for the user: what was added for this repo, any choices you made
for them (hosts, ports, pins, the bind-address approach, Claude Code's
telemetry), what you verified and what you couldn't, and the first-run steps
from the README: install sbx, the host-wide settings, the token in
`~/.config/<owner>/<repo>/gh.env` with `chmod 600`, then `.sandbox/start.sh`.
Point out that `start.sh` runs on their machine from the working tree, so
even checking out an agent branch makes the next run use the agent's
version: review `git diff
origin/HEAD sandbox-<slug>/<branch> -- .sandbox` (the two-dot form, so the whole
difference from the default branch; `git remote set-head origin --auto` if
`origin/HEAD` isn't set) before checking out or merging, and the same for the
`sbx/<name>/<branch>` branches `--reset` leaves. Point out
that the host-wide settings in step 2 of the README affect every sandbox on
their machine, that clone mode still lets the agent read untracked files
such as `.env`, and that `git push` through the proxy was verified on
2026-11-29 (sbx v0.54.1, `claude` workload with both kits) but is worth one
try on a throwaway branch with their own token. Ask whether they want to
use `claude remote-control` from the Claude app or claude.ai; if so, point
them at the optional `sbx settings set claude.remoteControl true` in step 2
of the README, which no script runs for them. Their own pushes go from their
normal checkout after `git fetch sandbox-<slug>`; a fresh clone made just
for the sandbox has no GitHub login. Don't commit unless they ask.
