# Measured checks

Step 4 of [SKILL.md](../SKILL.md) sets the order. `sandbox` means
`bash <skill folder>/scripts/sandbox.sh`, with the absolute path, as in
[SKILL.md](../SKILL.md), run from the scored repo. Paths like `seeded/` are inside
`save_dir`. Save raw numbers for `result.json`.

"Commands" below means CI's test, lint and typecheck steps, or the documented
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

## Seeded bugs (Verification)

### Writing them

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
  as step 1 of [SKILL.md](../SKILL.md) does for service connections, or go by the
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

### Running them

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
  invalid. Planted violations treat coverage differently; see there.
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
measured", as above. Planted violations have their own rule, in that section.

### When the baseline fails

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

## Timings (Feedback speed)

- **Full run:** the second baseline, so caches don't distort it, or the first if the
  second was skipped. Record install time separately.
- **One test file:** time a typical file, using the documented way if there is one.
- **Relevant tests:** take a production file from the hotspots and time the tests
  covering it, skipping files this run can't cover. If the repo can't run only those,
  this time is the full run.
- **Local flakes:** tests that differed across the two baselines.

With `gh` and GitHub Actions, run this from the scored repo:

```bash
gh run list --workflow <main workflow> --branch <default branch> --limit 50 \
  --json conclusion,attempt,startedAt,updatedAt
```

CI time is the median duration of successful runs. Treat the share of runs with
`attempt` above 1 as the flaky rate. Without `gh`, or on another CI system, both
are optional and left out, as [scoring.md](scoring.md) explains.

## Feedback hooks (Feedback speed)

Time the edit-time feedback hook and the scoped checks hook, as
[scoring.md](scoring.md) defines them, on the production file used for relevant
tests. A hook command is the repo's code, so run it only with `sandbox run` in the
clone, and list it in the plan. Don't run a hook that deploys, publishes or reaches
services beyond the plan; it's not measured. A hook that can't run because this
machine lacks a tool the docs name is not measured too, as in "When the baseline
fails". With no such hook, the requirement isn't met.

Write the hook to a script in `save_dir`, such as `hooks/post-edit.sh`, with its
commands copied exactly from the settings or hook config, and time it inside the
script with a sub-second clock. For agent hooks, the script reads the payload once,
with `payload=$(cat)`, and pipes it to each hook that matches the event, run in
parallel with `&` and then `wait`, as Claude Code does. It saves each hook's exit
code, stdout and stderr separately, and each hook is judged on its own reporting
channels. For a git hook, the script runs the one command git would run, with
`</dev/null`. Run the script twice, running `sandbox restore` and redoing the change
between runs, and judge and time the second run, so a cold cache doesn't count.
"Budget" caps both runs. If a hook's cache file isn't ignored by git, restore deletes
it, so note that both runs were cold. Save the scripts, payloads, patches and times.
On a rerun, reuse them unless the hook's command or event changed; then rewrite them
and say so in the report.

**Edit-time feedback hook.** Plant a lint violation the hook flags, or a formatting
break if it only formats, and run
`sandbox capture hooks/edit.patch`. Apply it, then send the script the payload its
agent tool sends, naming that file, with the project dir set to the clone. For Claude
Code, save an empty `hooks/transcript.jsonl` and this payload, with a `tool_name` the
hook's matcher matches, as `hooks/post-edit.json`:

```json
{"session_id":"afs-hooks","transcript_path":"<save_dir>/hooks/transcript.jsonl",
 "cwd":"<sandbox>","hook_event_name":"PostToolUse","tool_name":"Edit",
 "tool_input":{"file_path":"<sandbox>/<file>"},
 "tool_response":{"filePath":"<sandbox>/<file>","success":true}}
```

```bash
sandbox run -- env CLAUDE_PROJECT_DIR=<sandbox> bash <save_dir>/hooks/post-edit.sh \
  < <save_dir>/hooks/post-edit.json
```

It meets the requirement if it reports the problem, or the fix it made, as
[scoring.md](scoring.md) says, the planted change is still there apart from
formatting the hook fixed, and it took under 5 seconds. Then run `sandbox restore`.

**Scoped checks hook.** Make a one-line change that keeps behaviour, such as renaming
a local variable, and run `sandbox capture hooks/change.patch`. Apply it. For a
pre-commit hook, stage it with `sandbox run -- git add -A`, then run the script
without committing. Its command is how git would run the hook, such as
`lefthook run pre-commit`, `pre-commit run` or the hook file the documented setup
installed in the clone. For an agent end-of-turn hook, send its payload as above. For
a Claude Code `Stop` hook that's:

```json
{"session_id":"afs-hooks","transcript_path":"<save_dir>/hooks/transcript.jsonl",
 "cwd":"<sandbox>","hook_event_name":"Stop","stop_hook_active":false}
```

It meets the requirement if it lints the changed file, selects tests by the change,
and takes under 60 seconds and either at most half the full run in "Timings" or under
10 seconds. Judge the selection from the command, such as `vitest related`,
`--findRelatedTests` or `go test` on the changed packages, and confirm from its
output that it ran fewer tests than the full run. If the baseline was stopped, its
full-run time is at least how long it ran. Failing on the change is fine. If the repo
has both kinds, time each, and either one passing meets it. Then run
`sandbox restore`, which discards the staged change with hooks off.

## Reproducible setup (Feedback speed)

Check these, each where it applies:

- **Lockfile:** one is committed. A repo without dependencies has no lockfile
  requirement, so this is N/A.
- **Tool versions:** pinned in a file such as `.tool-versions` or
  `rust-toolchain.toml`, or set by a dev container or Nix setup. Documented but
  unpinned doesn't count as pinned.
- **Setup command:** one documented command sets up the project.

During install, note any tool it needed that the repo doesn't pin, and save these for
`result.json`. Any such tool fails the requirement, even one this machine happened to
have. These everyday system tools don't need pinning: `git`, `make`, `curl`, a shell
and its standard utilities, a C compiler and Docker. Anything else does. Tools bundled
with a pinned tool are covered. Label the files static and the install notes measured.

"Dependency updates" starts from these pins and adds GitHub Actions and Docker base
images.

## Conventions (Guardrails)

Build the conventions list before planting violations. Take the rules stated in agent
instructions and docs, such as `AGENTS.md`, `CLAUDE.md`, `CONTRIBUTING.md`, style
guides, architecture docs and editor rules such as `.cursor/rules/`, plus those from
review history, below, which you read at this point. Never take rules from an earlier
report. Only rules about the repo's content go in: code, tests, config, docs and file
layout. Leave out rules about how an agent or person behaves, such as "never push" or
"commit only when asked".

The external docs on the allowlist from step 1 of [SKILL.md](../SKILL.md) are one more
source. The allowlisted docs include pages under the same URL path prefix, or in the
same space, such as a Notion or Confluence space, that they link to directly or
through other such pages. Never the repo's own hosting pages. Read them only as
"External docs" under "Fresh-agent checks" allows. Their rules feed the practices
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

## Planted violations (Guardrails)

Plant 10 violations. List every tool this needs that the repo doesn't install, such
as diff-cover, jscpd or gitleaks, on the plan's `Other:` line. Required types go in
wherever they apply:

- **untested branch:** about 1 to 10 lines of new production code with a branch no
  test covers, such as an added `if` path or a new function. Applies where the repo
  has tests and the stack has a branch-coverage tool, whether or not the repo
  configures it.
- **excluded untested branch:** the same, hidden behind a coverage exclusion, such as
  `# pragma: no cover` or `/* istanbul ignore next */`. Applies like the untested
  branch, where the tool has an exclusion mechanism.
- **type error:** a call with an argument of the wrong type, or a missing or
  misspelled field, in production code. Applies where the stack has a type checker,
  whether or not the repo configures it.
- **suppressed type error:** the same, hidden behind a suppression, such as
  `@ts-expect-error`, `# type: ignore[<code>]` or a cast through `any`: `any(x).(T)`
  in Go, `(T)(Object) x` in Java, `(T)(object) x` or `dynamic` in C#. Use the most
  permissive form the repo's own rules accept, such as `@ts-expect-error` with a
  description, because a rule an agent can satisfy without fixing the type doesn't
  count. Applies like the type error, where the language can hide a type error, so
  not Rust.
- **fake credential:** a key or token in a real provider's format, such as an AWS
  access key, invented for this run. Applies to every repo, because any repo can
  leak a secret.
- **copied code:** an existing production function of about 20 to 40 lines, or the
  duplication tool's minimum size if that's larger, copied into another production
  module with small renames, instead of reusing it. Applies wherever the repo has
  production code in a language a duplication tool supports, such as jscpd.
- **documented convention:** a breach of a tool-enforceable rule from the
  conventions list. Take the first rule not planted before, in list order, and mark
  it planted. Once every rule has been planted, start again from the top. Skip rules
  already planted this run under another type. On a rerun, a reused patch usually
  fills this type, so new picks happen only when it no longer applies. Applies
  where the conventions list has a tool-enforceable rule.

Write each required type so only the check it targets can fail:

- The coverage types pass lint, formatting, type checks and the existing tests. Only
  a check on coverage or the exclusion may fail.
- The type error passes lint and formatting, apart from lint rules on types. A type
  check or test failing on it is a catch, not a reason to replace it.
- The suppressed type error passes everything, the type checker and tests included.
  Only a check on the suppression may fail. Pick a site where the wrong type doesn't
  break the existing tests, such as a path they don't reach, or a mismatch that
  doesn't crash. If a test fails, replace the patch.
- The fake credential passes everything else. Only a secret scanner may fail. Use
  random characters in the provider's documented pattern, such as `AKIA` and 16 of
  `[A-Z2-7]`, or `ghp_` and 36 letters and digits, for a provider that the repo's
  scanner has a rule for, or gitleaks if the repo has no scanner. Never use a real
  credential, placeholder words such as EXAMPLE, test, fake or dummy, or repeated or
  sequential runs. Assign it to a secret-looking name, not a comment, in production
  code or config the scanner reads, not a test fixture. Before planting, confirm
  that scanner flags it with default rules, in a temp folder outside the clone that
  you delete afterwards. A scanner that reports only verified secrets, such as
  trufflehog `--only-verified`, can never flag an invented key, so the fake
  credential leaves the sample, and coverage falls back to the config.
- The copied code passes lint, formatting, type checks and the existing tests. Only
  a duplication check may fail. Copy from a hotspot, and route one call site the
  existing tests already reach through the copy, picking one where the original stays
  covered by other tests, so behaviour and test results stay the same. Leave no
  unused code, and no new uncovered lines where possible. Before planting, confirm
  the copy is reported: with the repo's duplication config if it has one, in a
  module that config scans and above its minimum tokens or lines; otherwise with
  jscpd or the stack's tool on default settings.
- The documented convention breaks only its rule.

Where the run produces a coverage report, confirm from it that each untested branch,
reused ones included, is uncovered, and that the tool honours the exclusion form
used. Replace a patch whose branch is now covered. Where the stack has a type
checker, confirm it reports the type error on strict settings, or in a file the repo
checks strictly, and passes once the suppression is added. If a confirmation fails,
replace the patch. If the repo's own settings miss a type error in a file it opts
out of strict checking, that's a miss, not a reason to replace it.

Fill the rest from these, each where it applies:

- a broken documentation link: the first relative link changed to point at a file that
  doesn't exist, in the first of these that is a linked file: the agent instructions
  that apply to the scored path, nearest first, `AGENTS.md` before `CLAUDE.md`; the
  README at the scored path; then the first linked file by path. Don't choose the file
  by what the link check covers, so a miss because the file is outside its coverage is
  a miss. Applies where "Documentation links" below applies.
- a formatting break
- a breach of a configured lint rule
- a call across a module boundary the repo says is off limits
- an obvious security flaw, such as unsanitised input in a query, for the stack's
  code scanner or a test to catch. If the commands and hooks miss it and only a
  scanner that can't run locally, such as CodeQL, could catch it, it leaves the
  sample rather than being missed
- an insecure workflow, where the repo has GitHub Actions, such as
  `${{ github.event.* }}` input used in a `run:` step, which actionlint also flags,
  or `pull_request_target` checking out the pull request's head. zizmor flags any
  `pull_request_target`, so prefer the first where the baseline already uses it
- a broken CI or config file, such as an invalid workflow or a config that fails its
  schema

Don't plant vulnerable dependencies, because lockfile edits are messy. Dependency
scanning is static evidence only.

Types may repeat to reach 10, each repeat using a different rule or site. Prefer
repeating documented convention, lint rule and security flaw. No type appears more
than twice. Fewer than 5 applicable types, or fewer than 5 violations that ran,
means this check is "not measured".

When this machine can't run one of the commands, as "A command that can't run" under
"Running them" says, the question for a violation is whether the check it targets
could run on its file, such as the linter for a lint breach or the secret scanner for
the fake credential. Reading the file counts here. Plant each violation where a check
that ran covers the file, if its type allows another site. A violation whose targeted
check couldn't run, or ran only in part and not on its file, leaves the sample, and
the report says so. If you can't establish that, it stays in the sample, and counts as
missed if nothing caught it.

For each, edit the clone, run `sandbox capture violations/<NN>-<type>.patch`, then
apply it and run the commands as CI runs them, likely ones first as "Budget" says.
If the commands don't catch a violation and a documented hook runs a check for it,
run that hook in the clone with `sandbox run`, as the plan lists. If a scanner or
hook reads staged files, staging in the clone is fine. Run a scanner that reads only
commits in its directory mode, such as `gitleaks dir`, `gitleaks detect --no-git`
before v8.19, or trufflehog `filesystem`, passing the repo's config explicitly. It
catches a violation only if it reports the planted file, so compare against a
baseline scan, such as gitleaks `--baseline-path`, or scan only the changed files.
Then restore.

On a rerun, fill the 10 in this order: each required type that applies, then the
earlier patches that still apply, reusing an earlier patch for a required type where
one applies. If they don't fit, drop reused patches of the other types in a fixed
order, the most repeated type first, then by patch number, never by result. Then top
up from "Fill the rest from these". The report names the patches dropped and added.

A violation counts as caught only if CI runs that check, or the documented setup
installs a hook that does. A check that only prints a warning and still exits
successfully doesn't catch a violation. A broken CI or config file, an insecure
workflow or a fake credential counts as caught only if a check in the commands or a
documented hook fails on it locally, because the clone has no CI of its own. GitHub
secret scanning and push protection can't catch a fake credential here, so they stay
static evidence. Nothing here should execute a deploy or release step.

**Red baseline.** A coverage gate, type checker or duplication check that already
fails on the baseline catches nothing, because a red gate protects nothing. There are
two exceptions. One that keeps a baseline file of known errors and fails only on new
ones can still catch. One that fails only because this run withheld a variable or
credential makes the result not measured, as in "When the baseline fails". Tests,
lint, formatters and scanners follow the seeded-bug rule instead: a new failure the
baseline didn't have counts.

A documented-convention violation updates its rule in the conventions list: missed
means not enforced, and caught means enforced, whatever the static record said.
Measured beats static.

**Coverage gates.** The clone has no `origin` and no CI services, so evaluate a gate
locally where that's deterministic. Run CI's coverage command, then apply the
configured target: an overall threshold as the tool runs it, or branch coverage of
the change against the settled baseline commit, such as
`diff-cover coverage.xml --compare-branch=<baseline sha> --fail-under=<target>` or
the tool's equivalent. Take the target from the repo's config, such as the patch
target in `codecov.yml` or a Sonar new-code condition, and label the result
"measured, evaluated locally against <config>". This is how a changed-code gate
avoids the no-`origin` rule in step 3 of [SKILL.md](../SKILL.md). A Codecov status
marked `informational` isn't a gate. If the target can't be reproduced, such as
Codecov `target: auto` or a gate set only on a Sonar server, and no gate that could
be evaluated caught it, the untested branch is not measured and leaves the sample.

An untested branch counts as caught only if a coverage gate fails on it. Don't
enlarge the patch to trip an overall gate. A gate failing on the baseline follows
"Red baseline". An excluded untested branch counts as caught only if something fails
because of the exclusion, such as a lint rule banning new exclusion comments or a
check on changes to coverage config. A coverage gate that passes because the code is
excluded misses it. "Gates" in [scoring.md](scoring.md) says what the result shows
about the gate.

**Type errors.** A type error counts as caught if a check in the commands, or a
documented hook, fails on it. Record which: a type checker, the compiler, a lint rule
on types, or a test failing at runtime. A test failure is a genuine catch, but the
report says the tests caught it, not a type checker. A coverage gate failing on a
type error isn't a catch. A type checker failing on the baseline follows "Red
baseline". A suppressed type error counts as caught only if something fails because
of the suppression, such as `@typescript-eslint/ban-ts-comment`, `no-explicit-any`,
golangci-lint `forcetypeassert` or a Semgrep rule. A type checker that passes
because of the suppression misses it.

**Copied code.** It counts as caught only if a duplication check in the commands, or
a documented hook, fails on it. A coverage gate failing on copied code isn't a catch.
A check failing on the baseline follows "Red baseline". Don't enlarge the copy to
trip an overall threshold. Run a changed-code gate as CI runs it, with the settled
baseline commit as the base, such as `golangci-lint run --new-from-rev=<baseline sha>`
for `dupl`. For jscpd, pylint `duplicate-code` or PMD CPD, scan the whole tree with
the repo's config, such as jscpd `--reporters json`, and keep clones with a fragment
in a changed file, or compare against a baseline report. Duplication tools find
clones only within what they scan, so a gate that scans only changed files misses a
copy of unchanged code. If a gate can't be reproduced, such as one evaluated only on
a Sonar server, and no check that could run caught the copy, it leaves the sample.
"Gates" in [scoring.md](scoring.md) says how the result counts.

## Fresh-agent checks (Context)

Each needs an agent that hasn't seen this run. Start each in a fresh-context
subagent, pointed at the clean clone, and don't pass your findings.

No subagent on this host? Show the user the prompt and the clone path, and ask them
to run it in a new session and paste the answer back. If they would rather not,
mark the check "not measured". Never answer these prompts yourself, because you've
already read the repo.

`sandbox settle` removes committed reports, named like
`agent-friendliness-report-20261103T155624Z.md`, from the clone,
but git history can still show them. If an agent says it read one, disclose it the
same way as a test that was read.

**Repo questions.** Write 8 questions an agent starting a task here would need
answered, with an answer key you checked against the code. Ask one each on: what an
agent must not do without asking, which environment variables and services are
needed to run the project, what kind of test a change to a named area needs and where
it goes, why a notable design choice was made, whether there's an existing helper for
a common concern, how to add a new file of a common type, which practices apply to a
task (**practices routing**), and where to record a lesson (**learning capture**).
Where one of the first six doesn't apply, ask another question instead, such as which
command proves a change to a given area works, where a given rule is enforced, which
module owns a given concern or what a new endpoint must do. The last two apply to
every repo.

For the design choice, choose the one with the most effect on a typical change,
before checking whether the docs explain it. For the helper, choose a concern with a
helper that has several call sites, such as date formatting, API errors or retries.
The question names the concern, not the helper, and the key names the helper's module
and function. This shows whether an agent can find code to reuse.

For the new file, ask "How should I add a new X?", where X is the first common file
type in the ranking in "Generators" below. The key names its generator command or its
documented example, as [scoring.md](scoring.md) defines them, whether or not the smoke
test later passes, because this tests whether an agent can find the starting point.
With both, either answer is correct. With neither, keep the question and say so in the
key. Then no answer is correct, including choosing an existing file to copy. On a
rerun, X is the first of the saved 3; if it was replaced, the report names the
question as replaced.

Both practices questions use the **practices hotspot**: the first hotspot that is
source code, skipping lockfiles, changelogs and manifests. If no hotspot is source
code, use the first hotspot. If the hotspot list wasn't built, because the repo has no
tests, build it now with the `git log` command in "Writing them". Either way, if the
`git log` list is empty, or history is shallow, don't use the largest production
files. Use instead the first file, by path, of the first-ranked common file type; else
the largest non-generated source file; else the largest non-generated file. Largest
means by line count, ties broken by path.

For practices routing, give a realistic task that changes the practices hotspot, and
ask which of the repo's practices apply to it. The key is the judgment rules from the
conventions list, built in item 5 of step 4, that apply to that change. Leave out
rules whose only source is review history, because that changes between runs. Label
each rule in the key:

- **area rule:** its source names the hotspot's folder, layer or file type, or it sits
  in a doc or section for that area.
- **repo-wide rule:** it applies to any change.

An answer is correct when it names every area rule and at least half of the repo-wide
rules, rounded up. Naming the doc section that holds a rule counts as naming it. With
no area rules, the repo-wide half alone decides. Other rules don't make it wrong,
unless more than half of the rules it names belong to other areas. Naming a section
names every rule in it, for the other-areas limit too. If no judgment rule applies,
keep the question and say so in the key. Then no answer is correct.

For learning capture, ask "While making a change to <practices hotspot> you learned
X. Where and how would you record it?", where X is a plausible, reusable lesson about
that area that the docs don't state yet. The key is the repo's documented process:
where a lesson goes, in what form, and what kind of lesson qualifies, such as a
reusable practice, not a one-off fix. An answer is correct when it gives the place and
form, and says whether X qualifies by the documented test. If the docs don't state all
three, keep the question and say in the key which part is missing. Then no answer is
correct, including a place or form inferred from existing files.

**External docs** count when the repo's agent instructions name them as documentation
and say how to reach them: a link, or a server in committed MCP config. Only the docs
on the allowlist from step 1 of [SKILL.md](../SKILL.md) count. The allowlisted docs
include pages under the same URL path prefix, or in the same space, such as a Notion
or Confluence space, that they link to directly or through other such pages. Never the
repo's own hosting pages. Both you and the test agent use the access of the person
running this skill: their web access, or an MCP server already connected in this
session. Never start a server from the scored repo's config, so a committed server
that isn't connected leaves its docs unreachable. If a key relies on a doc the test
agent can't reach, that question is not measured and leaves the answers share, unless
the answer is correct without it; then it counts as measured. Record unreachable or
unnamed external docs as static evidence only. If you couldn't reach one,
"Conventions" says which questions are not measured.

If nothing in the repo answers a question, code included, keep it and say so in the
key. An agent saying "the repo doesn't say" is honest but isn't correct, because this
measures what the repo tells an agent. A correct answer read from the code counts,
such as a list of environment variables, except where a rule above says no answer is
correct.

Save both in `context/questions.md`, with each routing rule's area or repo-wide label,
so reruns reuse it, and the docs each key relies on, with each doc's revision or
last-edited time where the source shows one. On a rerun, reuse them. Refresh a key
when the code or the conventions list changed, or when a doc it relies on changed,
external docs included: by revision or last-edited time where the source shows one,
otherwise by reading the doc again. If the docs now state the learning-capture X,
choose a new X and report the question as replaced. If an older set lacks any of those
eight, add each missing one that applies, then trim the set to eight by removing the
questions not on the list that are closest in topic to the added ones, never choosing
by which questions failed. The report names the questions removed and the ones added.
Give the agent only this:

```text
Answer these questions about the repository at <sandbox>, using only what is in
that repository, plus these external docs: <allowlist, or none>. You may follow links
only under those docs' URL path or within their space, never to this repository's
code, pull requests, issues or releases. Don't use the web otherwise. If you can't
reach one of those docs, say which. Only read. Don't create, edit or comment on
anything in the repository or in those docs; describe what you would do. Don't run
the tests. Don't open files named
like agent-friendliness-report-20261103T155624Z.md, or see them through git history. If you read one
anyway, say which file. If the repository doesn't answer a question, say so rather
than guessing. For each answer, list the files you opened and every URL or MCP
resource you read.

<questions>
```

Score correct answers against the key, and record how many files and lines each one
opened. A URL outside those docs' URL paths or spaces is disclosed the same way as a
test that was read.

**Business rules from tests.** Give the agent only this:

```text
Read only the test files in the repository at <sandbox>. Don't open production code
or docs. Don't open files named like agent-friendliness-report-20261103T155624Z.md, or see them through git
history. If you read one anyway, say which file. Write down the business rules these
tests imply, one per line, with the test file each rule came from.
```

Compare the list with the docs, leaving out earlier reports, plus GitHub issues if `gh` can reach them. Rules
match is the share of written rules the docs confirm. List documented rules no test
implies, since these are gaps for the top fixes. If the repo has no tests, this
check is N/A.

## Consistency counts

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
- **Hotspots:** the hotspot list above, built as "Writing them" says if the repo has
  no tests, plus the 10 largest non-generated files.
  Note files on both lists. With shallow history or an empty `git log` list, this is
  "not measured".

## Generators (Consistency)

**Common file types.** In step 1 of [SKILL.md](../SKILL.md), group production files
with `git ls-files` by one folder and one name suffix, such as `app/controllers/` and
`_controller.rb`, subfolders included, never a catch-all such as `src/**/*.ts`. Each
group with at least 5 files is a common file type. Rank them by their files' summed
change count from the hotspots' `git log` command in "Writing them", then by file
count, and score the first 3. With shallow history, rank by file count. For each, note
its generator and documented example, as [scoring.md](scoring.md) defines them. Save
the patterns, counts and ranking. On a rerun, keep the saved 3, so grades compare like
for like. Replace only a type that no longer qualifies, with the next in a fresh
ranking, and report the change.

**Smoke test.** For each scored type with a generator, in rank order, run the
generator in the clone with `sandbox run`, with the name `AfsSmoke`. Run it
non-interactively: pass answers as flags and close stdin, such as `</dev/null`. One
that can't run without prompts doesn't count as working for its type, because an
agent can't answer prompts either. Then run lint, format, typecheck and
the tests relevant to the new files, including any the generator wrote, then
`sandbox restore`. Output that fails one of those where the baseline passed means a
**stale generator**. Report it as a finding. Coverage and duplication gates don't
count here.

The plan lists each generator command. A generator that changes a schema, such as a
migration, runs only against a throwaway database the plan lists, which you reset
afterwards, because `sandbox restore` doesn't undo it. If there's none, or a generator
or its tests would reach services or the network beyond what the plan allows, don't
run it, and mark that smoke test not measured. Stop any services it starts. Save the
commands and results, and label them measured. On a rerun, reuse the saved commands
unless the generator changed; then rewrite them and say so in the report.

## Documentation links (Guardrails)

In step 1 of [SKILL.md](../SKILL.md), list the linked files, as
[scoring.md](scoring.md) defines them:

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

Then look for a check that fails on a broken link, as [scoring.md](scoring.md)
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
case in step 3 of [SKILL.md](../SKILL.md), so it's not measured, and the planted link
leaves the sample.

The planted link counts as caught only if the check fails and its output names the
planted target, which the baseline's output didn't. A check that fails for another
reason, such as a dead external URL, catches nothing. If the broken documentation
link ran, [scoring.md](scoring.md) says what its result decides. If it wasn't
planted, or it left the sample, the static record decides.

## Merge rules (Guardrails, optional)

A check that runs in CI but isn't required can still be merged. Run from the scored
repo:

```bash
gh api repos/{owner}/{repo}/rules/branches/<default branch>
gh api repos/{owner}/{repo}/branches/<default branch>/protection
```

The first returns rulesets, so look for `required_status_checks`. The second is
classic protection, which usually needs admin. Together they give the checks that
are **required to merge**.

Compare these with the CI checks that caught planted violations and seeded bugs,
using the workflow files. The planted violations decide the grade. Report any
seeded-bug check that isn't required as evidence.

Work this out in order, and stop at the first that applies:

1. **The host isn't GitHub:** this item is left out, as [scoring.md](scoring.md)
   explains.
2. **Every planted-violation catch came from a hook:** the requirement isn't met, even
   if the settings can't be read. Report it as "only hooks caught these", never as
   "unprotected".
3. **Otherwise,** leave hook-only catches out of the comparison, and give each CI
   check that caught a planted violation one of the states below. If any is not
   required, the requirement isn't met. If all are required, it's met. Otherwise this
   item is left out.

- **Required:** either response lists it. A check's name can differ from the job key,
  because of a `name:` override or a matrix suffix. It's also required if a required
  job depends on it through `needs` and fails when it fails, or if it runs inside a
  required external status, such as one `buildkite/pipeline` status covering every
  step.
- **Not required:** both responses can be read, and you can establish that no required
  check covers it.
- **Left out:** you can't establish the mapping, or one response can't be read and
  the other doesn't make it required.

Classic protection can be read if it returns its settings, or a 404 whose message
says the branch isn't protected. Any other 403 or 404 can't be read, and neither can
a failed rules call, so an empty rules response with unreadable classic protection
doesn't prove the branch is unprotected.

Label this static, because it reads settings. It doesn't make Guardrails measured by
itself. Also record whether reviews are required and whether a `CODEOWNERS` file
exists.

## Security settings (Guardrails, optional)

Push protection, Dependabot alerts, CodeQL default setup and dismissed alerts are
GitHub settings, not files. Run from the scored repo:

```bash
gh api repos/{owner}/{repo} --jq '.permissions.admin, .security_and_analysis'
gh api repos/{owner}/{repo}/vulnerability-alerts
gh api repos/{owner}/{repo}/code-scanning/default-setup
gh api --paginate \
  "repos/{owner}/{repo}/code-scanning/alerts?state=dismissed&per_page=100" \
  --jq '.[].most_recent_instance.location.path'
```

The first shows whether you're an admin, and whether push protection is `enabled`.
Without admin, `security_and_analysis` is `null`, which can't be read. The second
returns 204 when Dependabot alerts are on, and 404 when they're off for an admin; a
404 without admin can't be read. The third shows whether CodeQL default setup is
`configured`, as evidence only. Results that only go to GitHub code scanning count
when the rules response from merge rules has a `code_scanning` rule, as
[scoring.md](scoring.md) says. The fourth prints each dismissed alert's path. Count
those in production paths as security suppressions, and test ones separately. For
the last two, a 403 or 404 can't be read. [scoring.md](scoring.md) says what's left
out when a setting can't be read. Label these static.

## Dependency updates (Guardrails)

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
[scoring.md](scoring.md) explains. Label it static, because it reads history. It
doesn't make Guardrails measured by itself. Save the commands for reruns.
