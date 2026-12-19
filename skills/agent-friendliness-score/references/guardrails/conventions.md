# Conventions (Guardrails)

Build the conventions list before planting violations. Take the rules stated in agent
instructions and docs, such as `AGENTS.md`, `CLAUDE.md`, `CONTRIBUTING.md`, style
guides, architecture docs and editor rules such as `.cursor/rules/`, plus those from
review history, below, which you read at this point. Never take rules from an earlier
report. Only rules about the repo's content go in: code, tests, config, docs and file
layout. Leave out rules about how an agent or person behaves, such as "never push" or
"commit only when asked".

The external docs on the allowlist from step 1 of [SKILL.md](../../SKILL.md) are one more
source. The allowlisted docs include pages under the same URL path prefix, or in the
same space, such as a Notion or Confluence space, that they link to directly or
through other such pages. Never the repo's own hosting pages. Read them only as
"External docs" in [fresh-agent-checks.md](../context/fresh-agent-checks.md) allows. Their rules feed the practices
routing key only: never plant them, and leave them out of conventions enforced.

If you can't reach an allowlisted doc, a question is not measured when the
instructions route its topic to that doc, judged by the link text or the heading the
link sits under. Practices routing is not measured when they route practices to it,
and learning capture when they route adding a practice to it. Other questions are
measured on what you could reach. Record which questions each unreachable doc
affected.

Order the list so it can't be chosen: doc sources sorted by path, rules in the order
they appear in each file, then external docs in the order the instructions link them,
each linked page's rules after its parent page's, in link order, then review-history
rules in comment order. Paraphrase each rule once, with its source, and classify it:

- **tool-enforceable:** a lint rule or structural test could check it without
  judgment, such as "don't import from `internal/` across packages" or "use the
  logger, not `console.log`".
- **judgment:** it needs a person to weigh it, such as "keep functions readable".

Record for each tool-enforceable rule the lint rule or structural test that enforces
it in CI or a documented hook, or none. A rule the formatter or a configured lint
rule already covers counts. A planted result overrides this.

Save the list in `guardrails/conventions.md`. On a rerun, reuse it: add rules the
docs now state, drop rules they no longer state, keep review-history rules unless the
docs contradict them, keep each classification unless the wording changed, and report
what changed.

**Review history** is one more source, if `gh` can read review comments. Run from
the scored repo:

```bash
gh api "repos/{owner}/{repo}/pulls/comments?per_page=100&sort=created&direction=desc"
```

Add each convention corrected at least twice to the list, paraphrased, with review
history as its source. If review history can't be read, the list comes from the docs
alone; say so in the evidence.
