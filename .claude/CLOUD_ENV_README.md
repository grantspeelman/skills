# Claude cloud environment

This file is for agents maintaining gps-skills. User install steps stay in `README.md`.

The cloud environment is already set up: claude.ai cloud sessions get the repo's pinned tools, and sessions started at the repo root load the working-copy skills.

## Tools

`.claude/settings.json` registers a SessionStart hook, `.claude/hooks/session-start.sh`. In claude.ai cloud sessions (`CLAUDE_CODE_REMOTE=true`) that hook installs the pinned mise into `/usr/local/bin`, trusts the checkout, runs `mise install` for the tools in `mise.toml` (ShellCheck, shfmt, rumdl, yamlfmt, ryl, actionlint, hadolint and gitleaks, with checksums in `mise.lock`), verifies that each of those tools runs, and puts mise's shims first on PATH through `$CLAUDE_ENV_FILE`. Local sessions skip the install. The hook is idempotent: mise is downloaded only when the pinned version is missing, and `mise install` skips tools already present.

The mise pin (`MISE_VERSION` and its SHA-256 checksums, from the release's `SHASUMS256.txt`) lives in `.claude/hooks/session-start.sh`. Keep it the same as the other pin sites named in `AGENTS.md`.

## Stop checks

`.claude/settings.json` registers `.claude/hooks/stop-checks.sh` as the Stop hook. At the end of each turn it runs only the checks related to the changed files: `bash -n`, ShellCheck and shfmt on changed shell files; rumdl on changed Markdown; yamlfmt and ryl on changed YAML; actionlint on changed workflows; hadolint on changed Dockerfiles; the reference checker and its tests; `mise lock --check`; and gitleaks on the changed content. Changed files are the uncommitted ones plus those changed by commits on this branch since it left the upstream default branch. On failure the hook exits 2 with a report on stderr, which Claude Code feeds back to the agent. `stop_hook_active` exits 0 at once so the hook cannot loop.

## Working-copy skills

`.claude/settings.json` registers this repo as the `gps-skills` marketplace (a relative `./` directory source) and enables `gps-skills@gps-skills`. Sessions started at the repo root therefore load the skills from the working copy, uncommitted edits included.

That registration repoints the user-wide marketplace entry, so other projects can pick up the clone too. An existing install switches from the next session.
