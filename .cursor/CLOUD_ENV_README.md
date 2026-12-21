# Grok Build cloud environment

This file is for agents maintaining gps-skills. User install steps stay in `README.md`.

The cloud environment is already set up: Grok Build Cloud Agents get the repo's pinned tools, and working-copy skills load.

## Tools

`.cursor/environment.json` defines the Cloud Agent environment. `baseInstall` finds the checkout and runs `.cursor/install-mise.sh`, which installs the same pinned mise as Claude's SessionStart hook into `/usr/local/bin`. `install` finds the checkout and runs `.cursor/install-tools.sh`, which trusts the checkout, runs `mise install` for the tools in `mise.toml` (ShellCheck, shfmt, rumdl, yamlfmt, ryl, actionlint, hadolint and gitleaks, with checksums in `mise.lock`), links the real binaries onto PATH in `/usr/local/bin`, and checks that each linked tool runs. The binaries are linked rather than shimmed: a mise shim looks up the tool version from the current directory and fails outside the trusted checkout. `~/.local/bin` is not on PATH on this image.

Saved Builds check the repo out at `/agent/repos/skills`; this Cloud Agent uses `/workspace`. `.cursor/environment.json`'s `baseInstall` and `install` commands, and `.cursor/install-tools.sh`, look in those paths, then the current directory, then git toplevel. `.cursor/install-mise.sh` never searches for the checkout; it `cd`s to `/tmp` and installs mise into `/usr/local/bin`. Both install scripts are idempotent.

The mise pin (`MISE_VERSION` and its SHA-256 checksums, from the release's `SHASUMS256.txt`) lives in `.cursor/install-mise.sh`. Keep it the same as the other pin sites named in `AGENTS.md`.

## Working-copy skills

`.agents/skills` and `.cursor/skills` are symlinks to `../skills`, so Grok Build loads the working-copy skills, uncommitted edits included. `skills/` stays the plugin root.

## Stop checks

`.cursor/hooks.json` registers `.cursor/hooks/stop-checks.sh` as the Stop hook. That script wraps Claude's `.claude/hooks/stop-checks.sh`. Grok sends JSON on stdin and expects JSON on stdout. Only a completed turn is checked. On checker success the wrapper prints `{}`. On checker failure it returns a `followup_message` with the checker report. Follow-up turns are rechecked; Grok's `loop_limit` is the loop guard. Claude's checker itself is unchanged.
