# Planted violations (Guardrails)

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
  a duplication check may fail. Copy from a hotspot, as
  [seeded-bugs.md](../verification/seeded-bugs.md) lists them, and route one call site the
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
  a miss. Applies where [Documentation links](documentation-links.md) applies.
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
"Running them" in [seeded-bugs.md](../verification/seeded-bugs.md) says, the question for a violation is whether the check it targets
could run on its file, such as the linter for a lint breach or the secret scanner for
the fake credential. Reading the file counts here. Plant each violation where a check
that ran covers the file, if its type allows another site. A violation whose targeted
check couldn't run, or ran only in part and not on its file, leaves the sample, and
the report says so. If you can't establish that, it stays in the sample, and counts as
missed if nothing caught it.

For each, edit the clone, run `sandbox capture violations/<NN>-<type>.patch`, then
apply it and run the commands as CI runs them, likely ones first as [Budget](../budget.md) says.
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
credential makes the result not measured, as in "When the baseline fails" in [seeded-bugs.md](../verification/seeded-bugs.md). Tests,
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
avoids the no-`origin` rule in step 3 of [SKILL.md](../../SKILL.md). A Codecov status
marked `informational` isn't a gate. If the target can't be reproduced, such as
Codecov `target: auto` or a gate set only on a Sonar server, and no gate that could
be evaluated caught it, the untested branch is not measured and leaves the sample.

An untested branch counts as caught only if a coverage gate fails on it. Don't
enlarge the patch to trip an overall gate. A gate failing on the baseline follows
"Red baseline". An excluded untested branch counts as caught only if something fails
because of the exclusion, such as a lint rule banning new exclusion comments or a
check on changes to coverage config. A coverage gate that passes because the code is
excluded misses it. "Gates" in [grading.md](../grading.md) says what the result shows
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
"Gates" in [grading.md](../grading.md) says how the result counts.
