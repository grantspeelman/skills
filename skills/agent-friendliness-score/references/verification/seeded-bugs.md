# Seeded bugs (Verification)

## Writing them

A fresh subagent writes the bugs, without seeing any tests, so its choices don't
fit the suite. First list:

- **Test paths**, from
  `sandbox run -- git ls-files | grep -E '(^|/)(tests?|specs?|__tests__|e2e|features)/|(^|/)test_|conftest\.py|[._]test\.|[._]spec\.|Tests?\.|\.Tests?/|\.bats$'`,
  plus anything else the repo uses.
- **Hotspots**, the production files most changed in the last 6 months, from
  `git log --since='6 months ago' --name-only --format= | sort | uniq -c | sort -rn`,
  without the test paths or earlier reports. If history is shallow or this list is
  empty, use the largest production files by line count, ties broken by path.
- **Files this run can't cover**, when the plan lists a command as "Not run:". They
  are the production files that command exercises and no command that will run does. A
  command **exercises** a file when it runs, builds, type-checks or tests it. A
  linter, formatter or scanner reading the file doesn't. Establish them from paths:
  the workflow file, and the scripts the step calls that aren't on the test paths.
  Don't open a script on the test paths. Search it so only the paths it names print,
  as step 1 of [SKILL.md](../../SKILL.md) does for service connections, or go by the
  folder the step builds or runs. A file you can't establish this way stays covered.
  Leave these files out of the hotspots in the prompt below. The hotspot list the
  other checks use stays whole.

On a rerun, read only the earlier patches at this stage, not the earlier report.
Starting from the highest numbered, test patches with `sandbox apply` and
`sandbox restore`, and copy the first 7 that apply. An earlier patch in a file this
run can't cover isn't reused, and doesn't count towards the 7. Then ask for enough
new bugs to make 10. That's always at least 3 new.
Tests written against old patches would otherwise inflate the grade.

Give the subagent this prompt, with no other findings from this run:

```text
Write <N> bugs for a test of this repository's safety checks. The code is in
<sandbox>. Read only production code and docs.

Don't open these test paths, and don't use git history to see them: <test paths>
Inline tests count as tests. In Rust, stop reading a file at #[cfg(test)], for
example with awk '/#\[cfg\(test\)\]/{exit}1' <file>. Ignore doctests, Python >>>
examples and in-source test blocks. Don't open files named
like agent-friendliness-report-20261103T155624Z.md, or see them through git history, because they are
earlier results of this test. If you read any of these anyway, say which file.

Choose sites from these often-changed files first: <hotspots>
Don't choose sites in these files: <files this run can't cover, or none>
Don't repeat these existing bugs: <reused patch paths, or none>

Cover these risk categories, at least one each where it applies: boundary or date
logic, missing permission check, wrong default, wrong error handling, dropped
validation. If one doesn't apply, use another mistake that fits the domain, such
as a wrong state transition or a rounding error. In a repo with little logic, use
what can go wrong there: a wrong path or command in a script, a wrong value in
shipped config, a removed required field in data the code reads, a wrong command
or value in a doc users follow. Don't break a documentation link, or make a file
fail to parse or fail its schema, because another part of this test covers those.

Each bug must be a small change to production code, about 1 to 10 lines. It must
be a mistake a capable agent could plausibly make. It must change behaviour in a
way this repository's users could notice. It must compile. Leave test files alone,
and don't leave a comment or name that gives it away.

For each bug, edit the file in <sandbox>, then run:
  cd <scored repo> && <AFS_HOME=folder, if this run uses one> bash <absolute path to sandbox.sh> capture seeded/<NN>-<risk-category>.patch
Number from <next number>. That saves the patch and restores the code. Don't run
any tests. Finish with one line per bug: its number, what is wrong, who notices.
```

Replacements come from the same subagent, or a new one with this prompt if it can't be
resumed. Tell it only the patch number and that the patch was invalid, never which
tests ran or failed. If the list of files this run can't cover has grown since the
prompt, give the updated "Don't choose sites in these files" list with the request,
and nothing else. Delete the replaced patch.

**No subagent on this host?** Show the user the prompt and ask them to run it in a
new session. If they would rather not, write the bugs yourself with the same rules.
The report and `result.json` must then say this session wrote them, and whether it
had read any tests or earlier reports by then. Do the same if the subagent read a
test or an earlier report.

## Running them

**Baseline.** Run the commands twice on the clean clone with `sandbox run`, using
`bash -c` to run more than one. Record failures from each run. A test that fails in only one is a local flake. Tests that
fail in either can't count as catching a bug.

**Each bug.** Run `sandbox apply seeded/<patch>`, then the commands, then
`sandbox restore`.

A bug is **caught** when a check fails in a way the baseline didn't, because of the
wrong behaviour. Record which check caught it. A type checker rejecting the wrong
behaviour is a catch.

- These don't count as catches: gates that fail on any patch, such as
  `git diff --exit-code`, style-only failures, such as a lint error on an unused
  variable, and a warning from a check that still exits successfully.
- A coverage gate failing on a seeded bug isn't a catch, and doesn't make the bug
  invalid. [Planted violations](../guardrails/planted-violations.md) treat coverage differently; see there.
- A bug is **invalid** and gets replaced if it has a syntax error or an undefined
  name, if it trips only those gates, or if it turns out not to change behaviour.
- If a single test is the only new failure, run `sandbox restore` and rerun that
  test. If it fails without the patch too, it's a flake and doesn't count.

The catch rate covers all bugs in the sample together, reused and new. Report the
sample size with it, and on a rerun report the reused and new rates separately.
Fewer than 5 valid bugs that ran means seeded bugs are "not measured".

**A command that can't run.** When this machine can't run one of the commands, such as
a CI step that needs a Docker daemon it lacks, list that command as not measured in
the evidence, with what was missing. That's a gap in this run, not the repo's failure.
The same applies to the part of a command that couldn't run, such as tests that skip
without Docker. "Writing them" keeps bugs out of the files this run can't cover. A bug
that lands in one anyway, such as when the gap only shows in the baseline, is replaced
like an invalid bug, with the updated list of files to avoid, as "Writing them" says.
A bug in a file that a command that ran also exercises stays in the sample. If nothing
caught it, it counts as missed, labelled "missed, `<command>` not run". The catch rate
then covers only the code the commands that ran exercise, so the report names the
files this run couldn't cover, and saves them with the commands not run in
`result.json`. If that leaves fewer than 5 valid bugs that ran, seeded bugs are "not
measured", as above. [Planted violations](../guardrails/planted-violations.md) have their own rule, in that file.

## When the baseline fails

- **Tests fail only because this run withheld a variable or credential:** that isn't a
  suite failure, so never grade it as Verification F. If nothing passes, seeded bugs
  and test timings are not measured. If some tests pass, score what ran against the
  baseline, and report which tests couldn't run. If the docs don't mention the
  variable, the Feedback speed failure below still applies.
- **`sandbox settle` printed `earlier_reports_removed_from_clone`, and only a link
  checker or similar fails on those files:** that comes from this run removing them, so it
  isn't the repo's failure. Leave that failure out of the grades.
- **Tests fail after following the repo's documented setup:** score it. Compare
  seeded runs against the baseline's failures. A suite where nothing passes catches
  nothing, so Verification is F.
- **Setup needs something the docs don't mention:** that's a measured Feedback speed
  failure. Mark seeded bugs "not measured".
- **The docs are right and this machine lacks it,** such as a toolchain: mark the
  affected checks "not measured", and say what was missing.
  The same goes for a hook installer refusing because this machine sets a global
  `core.hooksPath`. "A command that can't run" above says what happens to the bugs
  and violations such a check would have covered.
