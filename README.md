# gps-skills

Grant Petersen-Speelman's preferred minimum set of agent skills, for Claude Code and Codex.

## Skills

- [`agent-friendliness-score`](skills/agent-friendliness-score/SKILL.md) – work in progress. Grades a repo A to F in five categories on whether it's agent friendly and follows practices that help code get built with agents. It plants bugs in a throwaway clone to see if a plausible but wrong change gets caught, measures the results, then names the top three fixes. You choose where the report goes, and it stays untracked until you decide otherwise. Run it with `/agent-friendliness-score` (Claude Code) or `$agent-friendliness-score` (Codex); neither will invoke it on its own.
- [`auto-alignment-before-action`](skills/auto-alignment-before-action/SKILL.md) – before acting on a request that changes state, checks the agent and you agree on the goal.
- [`decompose`](skills/decompose/SKILL.md) – turns a fuzzy goal into an agreed plan of thin vertical slices, each with a runnable done check, written to a file you commit with the work.
- [`discovery-to-gherkin`](skills/discovery-to-gherkin/SKILL.md) – turns your own discovery (rough notes, a voice memo or transcript of thinking an idea through) into a small Gherkin feature file in your repo's conventions (with NFR scenarios too when the repo writes NFRs as Gherkin), after a few quick questions on the unknowns that would change what gets built. Scenarios are tagged by what was assumed and by which to build first, plus a discovery doc of assumptions and ranked open questions. Calls with customers, stakeholders or a team work too. Works with any Gherkin runner.
- [`get-aligned`](skills/get-aligned/SKILL.md) – interviews you until you both agree on the goal and outcome.
- [`orchestrate`](skills/orchestrate/SKILL.md) – makes the session an orchestrator that delivers a plan of slices (such as one from `decompose`) by starting each slice, or parallel parts of one, in its own session, checking merges before dependent slices start and keeping you posted. It never changes the repo itself, and without remote-session tools it writes each session's brief for you to paste. Run it with `/orchestrate <plan-file>` (Claude Code) or `$orchestrate` (Codex); neither will invoke it on its own.
- [`setup-sbx`](skills/setup-sbx/SKILL.md) – sets up [Docker Sandboxes](https://docs.docker.com/ai/sandboxes/) in another repo, so you can run any coding agent (Claude Code, Codex, ...) there with permission prompts off, inside a microVM: a mixin kit with the repo's toolchain, a deny-by-default network allowlist and a repo-scoped GitHub token kept on the host. Run it with `/setup-sbx [project-slug]` (Claude Code) or `$setup-sbx`, optionally followed by the slug (Codex); neither will invoke it on its own.
- [`unslop`](skills/unslop/SKILL.md) – removes AI writing patterns from prose so it sounds human.

### Setting up a new repo from inside a sandbox

To run `setup-sbx` on a repo with no `.sandbox/` yet, from a throwaway sandbox,
see [skills/setup-sbx/setting-up-a-new-repo.md](skills/setup-sbx/setting-up-a-new-repo.md).

## Install as a Claude Code plugin

In Claude Code, run:

```text
/plugin marketplace add grantspeelman/skills
/plugin install gps-skills@gps-skills
```

Then restart Claude Code. To update later: `/plugin marketplace update gps-skills`.

If you start Claude Code at the root of a clone of this repo and trust the folder, the repo's settings point the `gps-skills` marketplace at that clone, and the skills load from the working copy, uncommitted edits included. If you already installed the plugin, the switch takes effect from your next session. The marketplace entry is user-wide, so other projects can pick up the clone too, though Claude Code usually goes back to GitHub on its own after a session elsewhere. To switch back to GitHub, run `/plugin marketplace add grantspeelman/skills`.

## Install as a Codex plugin

In a terminal, run:

```text
codex plugin marketplace add grantspeelman/skills
```

Then in Codex, open `/plugins`, choose the `gps-skills` marketplace and install `gps-skills`. Restart Codex and the skills show up under `/skills`, or call one with `$<name>`. To update later: `codex plugin marketplace upgrade gps-skills`.

If you start a Grok Build session at the root of a clone of this repo, `.agents/skills` and `.cursor/skills` point at `skills/`, so the working-copy skills load, uncommitted edits included.

The sandbox setup that `setup-sbx` creates works with any agent sbx runs, Codex and Claude Code included. To work on this repo in one, see [`.sandbox/README.md`](.sandbox/README.md).

This repo's own checks are [`scripts/lint.sh`](scripts/lint.sh), which lints and format-checks the shell scripts (ShellCheck, shfmt), Markdown (rumdl), YAML (yamlfmt, ryl), workflows (actionlint) and Dockerfiles (hadolint), and gitleaks, all pinned in [`mise.toml`](mise.toml) and `mise.lock`: run `mise install` to get them (claude.ai cloud sessions, Grok Build Cloud Agents via [`.cursor/environment.json`](.cursor/environment.json) and the install scripts, the sandbox and CI do it for you).
