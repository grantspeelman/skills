# Dependency updates (Guardrails)

## Grading

**Dependency updates** is how pinned versions get moved forward. Without it, pins go
stale, and an agent asked to update one may change the version and not regenerate the
lockfile, or miss a pin somewhere else. It applies whenever the repo pins anything: a
committed lockfile, tool versions (mise, asdf `.tool-versions`, `rust-toolchain.toml`,
`.nvmrc` and the like), GitHub Actions pinned by version tag or SHA, or Docker base
images pinned by version tag or digest. A branch, such as `@main`, or `latest`, such
as `FROM image:latest`, isn't a pin. It's N/A only when nothing is pinned. Each pinned
kind is an **ecosystem**. One with no built-in Dependabot ecosystem or Renovate
manager is N/A for the automated level, unless an update workflow covers it. If every
ecosystem is N/A for automation, shown working is N/A too. The levels:

- **Documented:** for each pinned ecosystem, either documented update steps or
  automation that covers it. Steps are in the agent instructions, or a doc they or the
  README point to, such as `CONTRIBUTING.md`, and say which commands to run and what
  to regenerate and commit, such as "edit `mise.toml`, run `mise lock`, commit both".
  Vague advice, such as "keep things up to date", doesn't count.
- **Automated:** committed config opens version-update pull requests for every
  pinned ecosystem: `.github/dependabot.yml` with `updates:` entries, a Renovate
  config, or a scheduled CI workflow that opens update pull requests.
  "Checking" below says how to read each. Dependabot alerts are a security
  setting, not version updates, so they don't count here.
- **Shown working:** an update pull request from that automation, such as one by
  `dependabot[bot]` or `renovate[bot]`, was merged in the last 90 days. This is
  optional, and "Checking" below says how to read it. Without one, record the
  automation as "configured, not shown working", which fails A only when its config
  is at least 90 days old. A younger config is left out as "not yet shown", with the
  reason.

Record as static evidence each pinned ecosystem with its files, the update docs, the
automation config with the ecosystems it covers, the ecosystems it leaves out, and the
newest merged update pull request with its author and date, or why it was left out.

## Checking

List every pinned ecosystem, with its files: each lockfile's package manager, each
tool-version file, GitHub Actions in `.github/workflows/` and `action.yml` files
pinned by version tag or SHA, and Docker base images in a `FROM` line pinned by
version tag or digest. A branch, such as `@main`, or `latest`, such as
`FROM image:latest`, isn't a pin. Check every directory, not just the root. If
nothing is pinned, this is N/A.

**Documented.** For each pinned ecosystem, look for either documented update steps or
automation that covers it, as below. Steps are in the agent instructions, the README
or the docs they point to, and give the commands and what to regenerate and commit.
Vague advice, such as "keep things up to date", doesn't count.

**Automated.** Read the config and map it to the ecosystems:

- **Dependabot:** `.github/dependabot.yml`. Each `updates:` entry covers one
  `package-ecosystem` in its `directory` or `directories`. An entry with
  `open-pull-requests-limit: 0` opens no version updates, so it doesn't count.
- **Renovate:** `renovate.json`, `renovate.json5`, `.github/renovate.json`,
  `.github/renovate.json5`, `.gitlab/renovate.json`, `.gitlab/renovate.json5`,
  `.renovaterc`, `.renovaterc.json`, `.renovaterc.json5`, or a `renovate` key in
  `package.json`, which is deprecated but still read. Renovate updates every manager
  it detects, unless `enabledManagers`, `ignorePaths` or a package rule with
  `enabled: false` turns some off.
- **A scheduled workflow:** a CI workflow on a `schedule` that updates pins and opens
  a pull request, such as one running `mise upgrade --bump` with
  `peter-evans/create-pull-request`. Plain `mise upgrade` leaves exact pins as they
  are.

An ecosystem is covered if one of these opens update pull requests for it. List the
uncovered ones. Label the files static.

**Shown working (optional).** Only when automation is configured, and N/A when every
ecosystem is N/A for automation. Run from the scored repo, with the author for the
tool the config uses:

```bash
gh api "search/issues?q=repo:{owner}/{repo}+is:pr+is:merged+merged:>=<date 90 days ago>+author:app/dependabot&sort=created&order=desc&per_page=100" \
  --jq '.total_count, ([.items[] | {u: .user.login, t: .title, m: .pull_request.merged_at}] | max_by(.m) // empty | [.u, .t, .m] | @tsv)'
```

Write the date as year, month and day, such as `2026-09-16`. Swap the last qualifier
for the automation's author: `author:app/renovate` for the Renovate app,
`head:renovate/` for self-hosted Renovate, `author:app/github-actions` for a workflow
running as `github-actions[bot]`, or `author:<login>` for another known bot account.
The command prints the count and the newest merged pull request.

Any merged update pull request since that date meets it. If the search can be read
and finds none, check when the config was added:

```bash
git rev-parse --is-shallow-repository
git log --diff-filter=A --format='%as' -- <config file> | tail -n 1
git log -S '"renovate"' --format=%as -- package.json | tail -n 1
```

The first prints `true` in a shallow checkout. Then the date can't be trusted, so
leave the item out with that reason. Use the third instead of the second when Renovate
is configured through the `package.json` key. If the config is at least 90 days old,
record "configured, not shown working", which fails A. If it's younger, the item is
left out as "not yet shown", with that reason. If the host isn't GitHub, or a call
fails, such as no network, a 403 or a 422, this item is left out, as
[grading.md](../grading.md) explains. Label it static, because it reads history. It
doesn't make Guardrails measured by itself. Save the commands for reruns.

## Fix

**Dependency-update fix.** When updates aren't documented, suggest a short "Updating
dependencies" section in `AGENTS.md` naming the commands for each pinned ecosystem
and what to regenerate and commit, such as "edit `mise.toml`, run `mise lock`, commit
both", for "Guardrails D to C". When an ecosystem has no automation, name the config
and the ecosystems it's missing, such as "add `github-actions` and `docker` entries to
`.github/dependabot.yml`" or "add a Renovate config, which also covers `mise.toml`",
for "Guardrails C to B". When automation is configured, not shown working, suggest
finding why no update pull request merged, such as failing checks on its pull requests
or ones left open without review, for "Guardrails B to A".
