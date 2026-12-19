# Documentation links (Guardrails)

## Grading

**Documentation links are checked** when CI fails on a relative link in a Markdown
file that points to a file or folder missing from the repo. Without the check, links
go stale as files move, and an agent following one from the instructions finds
nothing. A **relative link** is a Markdown link, image or reference definition whose
target is another file or folder in the repo, of any type. A link to a heading in the
same file, an HTML `href` or `src`, a path in backticks and a Claude `@AGENTS.md`
import aren't relative links. The **linked files** are the tracked Markdown files with
a relative link, leaving out generated and vendored files, test fixtures and
templates, as "Checking" below lists them. When scoring a package, they're the
linked files under that path, plus the linked files among the agent instructions that
apply to it. With no linked files, this is N/A. The check must cover every linked
file, so one that runs on `docs/` only doesn't count while the README is a linked
file. Established tools are remark-validate-links, lychee, markdown-link-check and a
docs site build that fails on a broken link, such as `mkdocs build --strict`. A custom
script counts too, for this requirement at any grade. markdownlint alone doesn't
count, because it doesn't check that a link to another file resolves. Heading anchors
and external URLs are optional. External URLs fail for reasons outside the repo, so a
repo that doesn't check them loses nothing, and a check of external URLs only doesn't
count. The broken documentation link in [planted-violations.md](planted-violations.md) is the measured
evidence. One the commands miss means links aren't checked, whatever the config says.
One they catch shows the check works on the file it was planted in, and the static
record still decides whether the check covers every linked file. A catch by a hook
alone counts in the catch rate, but doesn't meet this.

Record as static evidence the linked files, the documentation link check, or none,
whether CI fails on it, whether it's established or custom, the linked files it covers
and leaves out, and whether it checks heading anchors and external URLs.

## Checking

In step 1 of [SKILL.md](../../SKILL.md), list the linked files, as
"Grading" above defines them:

```bash
git grep -I -l -E -e '\]\([^)#:][^):]*\)' \
  -e '^ {0,3}\[[^]^][^]]*\]:[[:space:]]+<?[^#<[:space:]][^:[:space:]]*>?([[:space:]]|$)' \
  -- '*.md' '*.mdx' '*.markdown' ':!*agent-friendliness-report-[0-9]*Z.md'
```

The first pattern finds inline links and images with a relative target. The second
finds reference definitions, such as `[setup]: docs/setup.md`, and skips footnotes.
The pathspec keeps earlier reports, named like
`agent-friendliness-report-20261103T155624Z.md`, out, because they must not be read. A
repo's own file with a similar name, such as `agent-friendliness-report-guide.md`,
stays in. Leave out generated and vendored files, test fixtures and templates, and
files whose only matches aren't relative links, such as text in a code block. When
scoring a package, keep the files under that path, plus the linked files among the
agent instructions that apply to it. If no linked file is left, this is N/A. Save the
list and the command for reruns.

Then look for a check that fails on a broken link, as "Grading" above
defines it:

- **Where it runs:** CI workflow steps, the package scripts, Makefile or task targets
  those steps call, and pre-commit or other hook config. Only a check CI runs meets
  the requirement. One that runs only in a hook is evidence, and its catch counts in
  the catch rate.
- **Established tools:** `remark-validate-links` in a remark config or the
  `remarkConfig` key in `package.json`, with `remark --frail` or another setting that
  fails on warnings; lychee, as `lychee` or `lycheeverse/lychee-action`, with
  `lychee.toml`; markdown-link-check, with its JSON config; and a docs site build
  that fails on a broken link, such as `mkdocs build --strict`.
- **Custom:** a script of the repo's own that resolves link targets and exits non-zero
  on a missing one.
- **Doesn't count:** markdownlint alone, a check that only prints warnings, a job that
  `continue-on-error` lets pass, `lycheeverse/lychee-action` v1 without `fail: true`,
  because it reports broken links without failing the job, or a check of external
  URLs only, such as one that excludes relative paths.

Compare the linked files with what the check covers, from its arguments, its ignore
config and, for a site build, the files it builds. For a custom script, read the
script itself: the files it lists or walks, and what it skips. Its name, its
description and the CI step's name don't show what it covers. Record the linked files
the check leaves out. Any left out means the requirement isn't met. Also record
whether it checks heading anchors, such as lychee `--include-fragments`, and external
URLs. Label these static.

**Running it.** The link check is one of the commands, so it runs in the baseline and
on the planted link. Run as CI runs it, it goes on the plan's `Commands:` line. A
substitute goes on the `Other:` line. When CI runs it through an action, such as
`lycheeverse/lychee-action`, the action can't run in the clone, so run the tool with
the action's arguments, and list the tool on the `Other:` line. A link check that
requests external URLs reaches hosts the plan's `Services:` line doesn't cover.
remark-validate-links and `mkdocs build` make none. Where the tool can turn those
requests off, run the same command with them off, such as `lychee --offline`, say so
on the `Other:` line, and label the result "measured, external URLs off". Where it
can't, as with markdown-link-check, name the external requests on the `Other:` line.
Then, if the network is blocked, that run is not measured.

remark-validate-links fails on every file in the clone, because the clone has no
`origin`, unless the repo's config sets `repository: false`. That's the no-`origin`
case in step 3 of [SKILL.md](../../SKILL.md), so it's not measured, and the planted link
leaves the sample.

The planted link counts as caught only if the check fails and its output names the
planted target, which the baseline's output didn't. A check that fails for another
reason, such as a dead external URL, catches nothing. If the broken documentation
link ran, "Grading" above says what its result decides. If it wasn't
planted, or it left the sample, the static record decides.

## Fix

**Link-check fix.** When documentation links aren't checked, name the tool and the
CI step for this stack, such as "add remark-validate-links to the remark step in CI"
or "run `lychee --offline --include-fragments` on the Markdown files in CI". Suggest
checking relative links and heading anchors on every pull request, and external URLs
only in a scheduled job, where a site being down can't block a merge. It can move the
broken-link catch, the Guardrails catch rate and the Guardrails grade, such as
"Guardrails C to B".
