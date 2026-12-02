# gps-skills

Grant Petersen-Speelman's preferred minimum set of agent skills, for Claude Code and Codex.

## Skills

- [`agent-friendliness-score`](skills/agent-friendliness-score/SKILL.md) – work in progress. Grades a repo A to F in five categories on whether it's agent friendly and follows practices that help code get built with agents. It plants bugs in a throwaway clone to see if a plausible but wrong change gets caught, measures the results, then names the top three fixes. You choose where the report goes, and it stays untracked until you decide otherwise. Run it with `/agent-friendliness-score` (Claude Code) or `$agent-friendliness-score` (Codex); neither will invoke it on its own.
- [`auto-alignment-before-action`](skills/auto-alignment-before-action/SKILL.md) – before acting on a request that changes state, checks the agent and you agree on the goal.
- [`get-aligned`](skills/get-aligned/SKILL.md) – interviews you until you both agree on the goal and outcome.
- [`setup-sbx`](skills/setup-sbx/SKILL.md) – sets up [Docker Sandboxes](https://docs.docker.com/ai/sandboxes/) in another repo, so you can run any coding agent (Claude Code, Codex, ...) there with permission prompts off, inside a microVM: a mixin kit with the repo's toolchain, a deny-by-default network allowlist and a repo-scoped GitHub token kept on the host. Run it with `/setup-sbx [project-slug]` (Claude Code) or `$setup-sbx`, optionally followed by the slug (Codex); neither will invoke it on its own.
- [`unslop`](skills/unslop/SKILL.md) – removes AI writing patterns from prose so it sounds human.

### Setting up a new repo from inside a sandbox

**Not yet tried.** To run `setup-sbx` on a repo that has no `.sandbox/` yet,
use a throwaway sandbox with the plain agent and no repo kit. First set up the
host once as [`.sandbox/README.md`](.sandbox/README.md) says (install sbx,
`sbx login`, the deny-all preset, SSH agent forwarding off). Then, in the new
repo:

```console
cd <new-repo>
sandbox=<repo>-setup
sbx create --name "$sandbox" --clone -e CLAUDE_CODE_PLUGIN_PREFER_HTTPS=1 claude .
sbx policy allow network --sandbox "$sandbox" "github.com:443,api.github.com:443,codeload.github.com:443,raw.githubusercontent.com:443,objects.githubusercontent.com:443,release-assets.githubusercontent.com:443,docs.docker.com:443"
sbx run --name "$sandbox"
```

`sbx run` holds that terminal, so in another one set `sandbox=<repo>-setup`
again before the commands below.

The hosts let the agent install this plugin, read the sbx docs, and download
GitHub releases to hash (release downloads redirect to
`release-assets.githubusercontent.com`). Each is on port 443 only: a rule
without a port allows every port, `github.com:22` (SSH) included.
`CLAUDE_CODE_PLUGIN_PREFER_HTTPS=1` makes Claude Code clone the marketplace
over HTTPS instead of trying SSH first. Inside Claude Code, run
`/plugin marketplace add grantspeelman/skills`,
`/plugin install gps-skills@gps-skills`, then `/setup-sbx`. For Codex, use
`codex` as the agent in `sbx create`, open a shell in the sandbox
(`sbx exec -it "$sandbox" bash`) and run
`codex plugin marketplace add grantspeelman/skills`, then install
`gps-skills` from `/plugins` in Codex and run `$setup-sbx`.

The skill's verify step builds the kit with `docker buildx`, which needs
Docker Hub: allow `registry-1.docker.io:443`, `auth.docker.io:443` and
`production.cloudflare.docker.com:443` the same way. For anything else the
survey needs (nodejs.org, a package registry), `sbx policy log` shows what
was blocked, and `sbx policy allow network --sandbox "$sandbox" <host>:443`
allows it.

No GitHub token is needed: ask the agent to commit `.sandbox/` (and the
workflow) on a branch and not push. Then, on the host:

```console
sandbox=<repo>-setup                              # again, if this is a new shell
sbx exec "$sandbox" true                          # starts it again if it stopped on its own
git fetch "sandbox-$sandbox"
git diff origin/HEAD "sandbox-$sandbox/<branch>"  # review all of it: start.sh will run on your machine
git checkout -b sbx-setup "sandbox-$sandbox/<branch>"
git commit --amend --reset-author --no-edit       # if it's one commit: make it yours, not agent@…docker.internal
sbx rm "$sandbox"
```

Without the repo's kit there's no `git-identity@1`, so the agent commits as
`agent <agent@…docker.internal>`; the amend gives the commit your identity.

Then do the normal first run from the new `.sandbox/README.md` (the token in
`gh.env`, then `.sandbox/start.sh`), and push the `sbx-setup` branch from the
host.

## Install as a Claude Code plugin

In Claude Code, run:

```
/plugin marketplace add grantspeelman/skills
/plugin install gps-skills@gps-skills
```

Then restart Claude Code. To update later: `/plugin marketplace update gps-skills`.

## Install as a Codex plugin

In a terminal, run:

```
codex plugin marketplace add grantspeelman/skills
```

Then in Codex, open `/plugins`, choose the `gps-skills` marketplace and install `gps-skills`. Restart Codex and the skills show up under `/skills`, or call one with `$<name>`. To update later: `codex plugin marketplace upgrade gps-skills`.

The sandbox setup that `setup-sbx` creates works with any agent sbx runs, Codex and Claude Code included. To work on this repo in one, see [`.sandbox/README.md`](.sandbox/README.md).
