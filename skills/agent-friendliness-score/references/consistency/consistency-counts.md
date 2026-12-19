# Consistency counts

This is the weakest measure. A count can't tell an unfinished migration from a
deliberate choice, so label it low confidence.

- **Duplication:** measure the percentage with `jscpd`, or another tool that reports
  one, excluding generated and vendored code. pylint, `dupl` and PMD CPD don't report
  a percentage. If the repo configures a duplication tool, measure again with its
  ignored paths too, and grade that number if those paths hold under 10% of
  production lines. Otherwise grade the number with default exclusions. Always save
  the default number, so reruns compare like for like. If none can run, mark it
  "not measured".
- **Competing patterns:** choose at least 4 concerns that apply, such as error
  handling, validation, data access, HTTP calls, config, logging, auth checks or
  state. Count the distinct approaches with repeatable searches, and check whether
  the docs name a preferred one. Save the search commands, and reuse them on a rerun.
- **Hotspots:** the hotspot list from [seeded-bugs.md](../verification/seeded-bugs.md), built as "Writing them" there says if the repo has
  no tests, plus the 10 largest non-generated files.
  Note files on both lists. With shallow history or an empty `git log` list, this is
  "not measured".
