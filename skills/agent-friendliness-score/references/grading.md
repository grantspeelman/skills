# Grading

Rules version: 5

Bump it when a change to the files under `references/` can move a grade. `result.json`
saves it as `rules_version`, so a rerun can tell a rule change from a regression.

## Grading a category

A category gets a grade: A, B, C, D or F. Each step is worth 5 points, so A is 20,
B 15, C 10, D 5 and F 0. `result.json` stores both. There are no grades in between,
because they would add noise between runs. Put partial progress in the evidence and
raw metrics. There's no overall score.

A category is **measured** if any of its measured checks ran, or if you confirmed
the thing it measures doesn't exist. No tests is a measured F for Verification,
and no checks at all is a measured F for Guardrails. Use a grade's Measured clause.
Measured results decide the grade, even when the static evidence looks better.

A category is **static only** if none of its measured checks ran. Use the Static
clauses, which stop at C. Static means a file exists or a tool is configured. Step 8
of [SKILL.md](../SKILL.md) says how the report shows a static-only grade.

A committed report named like `agent-friendliness-report-20261103T155624Z.md` is a past result of this
skill. It never counts as documentation or evidence in any category. A repo's own
file with a similar name, such as `agent-friendliness-report-guide.md`, counts as
usual.

**Evidence filter.** Only count a piece of static evidence, or suggest a fix, if you
can answer "if this is missing, what goes wrong for an agent?". A license, code of
conduct, stale-issue bot or label automation has no clear answer, so it doesn't count.

**Fix forms.** Most categories give the form their fixes take. The grade change
a form gives, such as "Guardrails C to B", is the most that fix can claim. Step 7 of
[SKILL.md](../SKILL.md) decides what it does claim: the grade change only when the fix
removes the last blocker for that grade, and otherwise the metric it moves, such as
the catch rate, with how many blockers it removes.

To pick the grade:

1. If F's condition holds, grade F.
2. Otherwise take the highest of A, B and C whose requirements are all met.
3. If none is met, grade D. This covers any result that falls between grades.

Each row stands alone unless it says "All of X, plus".

Two kinds of missing requirement are treated differently:

- **N/A:** it can't apply to this repo, such as performance budgets on a small CLI.
  Drop it from the grade. The category can still reach A.
- **Not measured:** it applies, but the check couldn't run. It's never N/A, and it
  blocks any grade that names it. Show what it blocks as a ceiling, such as
  `C (ceiling: rules match not measured)`. A ceiling is a gap in this run, so it
  never counts as a top fix.

**Optional items.** Flaky rate, CI time, merge rules, GitHub security settings and
merged dependency-update pull requests live on a hosting service, so they say more
about access or the CI provider than about the repo. When they can't be reached, leave
them out, name each with the reason in the report, and don't show a ceiling. When they
can, they count like any other requirement. A repo on another CI system can still
reach A. [guardrails/merge-rules.md](guardrails/merge-rules.md) sets the order for merge rules, including when only
hooks caught violations.

**Gates.** A coverage or duplication gate is a check that fails CI, on the whole
codebase or on changed code. Both count the same. Codecov, Sonar and Qlty post a
status rather than failing a job, so a failing status counts unless it's marked
`informational`, and so does CI waiting on one, such as
`sonar.qualitygate.wait=true`. The planted violation the gate targets, caught in CI,
proves the gate exists. A gate that misses it still counts when the change met its
target, as with an overall threshold, or a changed-code coverage target the change
was above, and the miss only lowers the catch rate. It doesn't count when the change
falls outside what it checks, such as an ignored path, a language it doesn't cover,
a job that doesn't run, or a duplication scan of changed files only, because
measured beats static. An overall gate rarely catches one small change, which is why
the coverage and duplication fixes are gates on changed code.

**Suppressions** are comments and config entries that silence a check, such as
coverage exclusions or type-check escape hatches. Each category's `scoring.md` names its markers.
Count them per 1,000 lines of production code, leaving out generated, vendored and
test code, and save the searches for reruns. Suppressions are **checked** when a new
one fails a check unless it gives a reason, or needs a required review, such as
`CODEOWNERS` on the config with reviews required.

## Not proven

Under the five grades, add a "Not proven" line in these cases, using the first that
applies:

- If Verification isn't measured: "Not proven: Verification was not measured, so the
  repo's ability to catch a wrong change is unknown."
- If Verification is measured but fewer than 3 categories are: "Not proven: too few
  categories were measured to judge the repo as a whole."

Otherwise leave the line out.
