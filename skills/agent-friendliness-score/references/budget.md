# Running the measured checks

Step 4 of [SKILL.md](../SKILL.md) sets the order. `sandbox` means
`bash <skill folder>/scripts/sandbox.sh`, with the absolute path, as in
[SKILL.md](../SKILL.md), run from the scored repo. Paths like `seeded/` are inside
`save_dir`. Save raw numbers for `result.json`.

"Commands" in these references means CI's test, lint and typecheck steps, or the documented
equivalents if there's no CI. Save them in `result.json`, and on a rerun use the
saved ones unless they no longer exist.

## Budget

The plan sets a time budget, 60 minutes by default. Never ask again to stay inside
it. An "unknown" estimate is fine, because the budget is the limit.

- Run the baseline with CI's coverage settings, so later steps can reuse its
  coverage report.
- Keep the last quarter of the budget for items 5 to 10 of step 4. Stop running
  seeded bugs when you reach it.
- **Suite over 5 minutes:** run each bug against its relevant tests first. Run the
  full commands only on bugs those tests miss, while budget remains.
- **First baseline over a third of the budget:** skip the second baseline, so local
  flakes are not measured, and use relevant tests only.
- **First baseline still running at three quarters of the budget:** stop it. Seeded
  bugs are not measured.
- A bug missed by its relevant tests, with no budget left for the full commands,
  counts as missed and is labelled "missed by relevant tests". A bug that never
  ran leaves the sample, and the report says so.
- **Planted violations:** run the commands likely to catch each one first, such as
  lint, format, typecheck, a security scanner, a duplication check or a hook. For
  the coverage types, that's the coverage command: a changed-code gate needs only
  the tests covering the touched file, an overall gate the full run. Then run the
  full commands on any violation those miss. Plant the required types first. A
  violation that never ran leaves the sample.
- **Feedback hooks** run with item 3 of step 4, before the last quarter. Cap the cold
  run at about 2 minutes, and the judged run at its limit: 5 seconds for the
  edit-time hook, 60 seconds for the scoped checks hook. Hitting the cap fails. Skip
  the judged run when the cold run took more than twice the limit, because it fails.
- **Short of time in the last quarter,** drop work in this order: first, the full
  commands on violations their likely checks missed; then, violations beyond the
  first 5 that ran; then, a coverage type whose gate needs a full run that won't
  fit, which leaves the sample; then, generator smoke tests beyond the first; then,
  the first generator smoke test. Drop fresh agents and required types last. Fresh
  agents need the clean clone, so don't run them while a patch is applied or
  generator output is in the clone.
