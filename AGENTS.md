# AGENTS.md

This repo is a Claude Code and Codex plugin (`gps-skills`) that packages a set of skills.

## Layout

- `skills/<name>/SKILL.md` – one folder per skill, with any scripts and assets beside it
- `.claude-plugin/plugin.json` – plugin manifest
- `.claude-plugin/marketplace.json` – marketplace listing
- `.codex-plugin/plugin.json` and `.agents/plugins/marketplace.json` – the same for Codex
- `skills/<name>/agents/openai.yaml` – optional Codex-only skill settings
- `README.md` – skill list and install steps
- `.claude/settings.json` and `.claude/hooks/session-start.sh` – SessionStart hook that installs ShellCheck and gitleaks in claude.ai cloud sessions
- `scripts/` – repo checks, such as `check-skill-refs.sh` and its tests; not part of the plugin
- `.github/workflows/skills.yml` – fast CI for `scripts/` and the skills' references

## Rules

- Each skill needs a `SKILL.md` with `name` and `description` frontmatter. The name must match the folder name.
- When adding, removing or renaming a skill, update the list in `README.md`.
- Only `skills/` ships: a skill's links, paths and symlinks stay in its own folder (`template/` is its own root) and never point at this repo's README or docs, locally or on GitHub. `scripts/check-skill-refs.sh` checks this; the smoke test and `.github/workflows/skills.yml` run it.
- Keep the `name`, `version` and `description` in sync across the Claude and Codex manifests.
- When a change touches anything under `skills/`, bump `version` in `.claude-plugin/plugin.json` and `.codex-plugin/plugin.json`, keeping them the same. Use semver: patch when updating a skill, minor when adding a new skill, major when deleting or renaming a skill.
- Skills are shared by Claude Code and Codex. Claude-only frontmatter (`disable-model-invocation`, `argument-hint`) needs a Codex equivalent in `agents/openai.yaml`, and don't rely on a Claude-only tool without saying what to do without it.
- This repo's own `.sandbox/` and `.github/workflows/sbx-ci.yml` are `skills/setup-sbx/template/` rendered with the slug `gps-skills` (so `.sandbox/gps-skills/` and `.sandbox/gps-skills-github/`) and tailored for this repo (ShellCheck and gitleaks in the kit, no dependencies, services or ports, so no `.sandbox/compose.yaml`). When you change a generic part of either (the scripts, the kit's capabilities, the CI steps, the README's shared sections), make the same change in the other. The tailored parts (the `__PROJECT_*__` markers in the template) stay different.
- Keep the ShellCheck and gitleaks pins (versions and checksums) in `.claude/hooks/session-start.sh` in step with `.sandbox/gps-skills/gps-skills.dockerfile`, `.github/workflows/sbx-ci.yml` and `.github/workflows/skills.yml` (`skills.yml` pins only ShellCheck, x86_64).
- Don't commit secrets, customer data or PII. Use synthetic data in examples.
- Keep pull request titles and descriptions simple and high level, with a mermaid diagram where it helps explain the change.
- The primary agent coordinates and delegates every repository change (code, docs, configuration, anything else) to sub-agents, rather than making it itself.
- A sub-agent that didn't implement a change reviews it. The work isn't done until every review finding is addressed.
