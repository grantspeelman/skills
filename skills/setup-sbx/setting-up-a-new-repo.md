# Setting up a new repo from inside a sandbox

**Not yet tried.** To run [`setup-sbx`](SKILL.md) on a repo that has no
`.sandbox/` yet, use a throwaway sandbox with the plain agent and no repo kit.
First set up the host once as the template's
[`.sandbox/README.md`](template/.sandbox/README.md) says (install sbx,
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

The hosts let the agent install the `gps-skills` plugin, read the sbx docs,
and download GitHub releases to hash (release downloads redirect to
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

The repo's tools go in its mise config (`mise.toml` and `mise.lock`, see the
skill's step 4). The throwaway sandbox has no mise, and `mise lock` needs it
and the GitHub API. The agent can download the pinned mise into
`~/.local/bin` the way the rendered `.sandbox/start.sh` does (from
`github.com`, checking the template's checksum) and run `mise lock` there
(the hosts above cover GitHub; `mise-versions.jdx.dev:443` is optional and
saves API calls). Or have it leave `mise.lock` out, and run `mise lock` on
the host (with mise installed) after you fetch the branch, then commit the
lockfile with the rest.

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
