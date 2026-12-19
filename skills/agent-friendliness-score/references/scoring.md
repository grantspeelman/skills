# Scoring

Rules version: 5

Bump it when a change to scoring.md or checks.md can move a grade. `result.json`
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

**Fix forms.** Most categories below give the form their fixes take. The grade change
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
reach A. [checks.md](checks.md) sets the order for merge rules, including when only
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
coverage exclusions or type-check escape hatches. Each section names its markers.
Count them per 1,000 lines of production code, leaving out generated, vendored and
test code, and save the searches for reruns. Suppressions are **checked** when a new
one fails a check unless it gives a reason, or needs a required review, such as
`CODEOWNERS` on the config with reviews required.

## Verification

Can an agent prove a change is correct? "Catch rate" is the share of seeded bugs
caught.

A test is **self-confirming** if it would still pass with the behaviour wrong: it
has no assertion, checks only a value it set itself or a mock it set up, or works
out its expected value by copying the implementation. Sample 20 tests across the
hotspots.

| Grade | Static | Measured |
|-------|--------|----------|
| F | No tests. | No tests, no seeded bugs caught, or a suite where nothing passes. |
| D | Tests exist, but CI doesn't run them, or most of the sample is self-confirming. | Catch rate above 0% and below 40%. |
| C | CI runs the tests, coverage is reported, and at most 5 of the sample are self-confirming. | Catch rate at least 40%. |
| B | | Catch rate at least 60%, from at least 8 valid bugs. |
| A | | Catch rate at least 85%, from at least 8 valid bugs, a missing permission check caught where one applies, and at most 1 of the sample self-confirming. |

Coverage is low-weight evidence, and a high number doesn't raise the grade.

When this machine couldn't run one of the commands, the catch rate covers only the
code the commands that ran exercise, as [checks.md](checks.md) says. The evidence
lists that command as not measured, and names the files the run couldn't cover.

A mutation score the repo already reports, from a run in the last 30 days, is
supporting evidence. If it disagrees with the catch rate, report both, and the
catch rate decides. If seeded bugs did not run, it counts as the measured result:
at least 80% is a B, at least 60% a C, and anything lower a D.

## Feedback speed

How fast does an agent get a signal it can trust? "Relevant tests" is the time for
the tests relevant to a typical change. "Reproducible setup" means dependencies are
locked, tool versions are pinned, not just documented (a dev container or Nix setup
also counts), and one documented command sets up the project, each where it applies.

An **edit-time feedback hook** is a committed agent hook that runs after each edit,
lints or formats the edited file, and reports the result to the agent. For Claude Code
it's a `PostToolUse` hook in `.claude/settings.json` whose matcher covers the
file-edit tools, such as `Edit|Write`, reporting through exit 2 with stderr,
`"decision": "block"` with a `reason`, or `hookSpecificOutput.additionalContext`,
which all leave the edit in place. Another agent tool's after-edit hook counts too, if
its output reaches that tool's agent. If you can't confirm that from that tool's
documentation, record it as static evidence and it doesn't count. A hook in
`settings.local.json`, or one that stops the edit, such as a `PreToolUse` deny,
doesn't count. It applies to every repo, because Claude Code can work on any
repo.

A **scoped checks hook** lints the changed files and runs only the tests related to
the change, such as `vitest related`, `jest --findRelatedTests`, `go test` on the
changed packages or pytest-testmon. It's either a pre-commit hook the documented setup
installs, such as lefthook, pre-commit or husky with lint-staged, or an agent
end-of-turn hook in committed settings, such as a Claude Code `Stop` hook.

Each hook counts only when its timed run in [checks.md](checks.md) passes. Record
every agent and git hook, with its event and what it runs, as static evidence.

| Grade | Static | Measured |
|-------|--------|----------|
| F | No test command can be found. | No test command can be found or run. |
| D | A test command exists but is undocumented. | Following the docs fails, or relevant tests take 30 minutes or more. |
| C | One documented command proves a change works, and running a single test file is documented. | The documented command works, and relevant tests take under 30 minutes. |
| B | | The documented command works on a clean checkout, relevant tests take under 5 minutes, one test file runs in under 60 seconds, and the repo has a reproducible setup and a scoped checks hook. |
| A | | Relevant tests take under 60 seconds, one test file runs in under 15 seconds, no local flakes, flaky rate at most 2% and CI under 15 minutes (both optional), an agent can read logs and errors from the repo's documented tools, and the repo has a reproducible setup, a scoped checks hook and an edit-time feedback hook. |

**Hook fix.** When there's no scoped checks hook, or it failed its timed run, name the
hook and tools for this stack, such as "switch the pre-commit hook to lint-staged with
`vitest related`" or "add a `Stop` hook in `.claude/settings.json` running `go test`
on the changed packages". It can move Feedback speed, such as "Feedback speed C to B".
When there's no edit-time feedback hook, or it failed, suggest "add a `PostToolUse`
hook in `.claude/settings.json`, or the equivalent hook for the agent tool the repo's
instructions target, running <the stack's linter or formatter> on the edited file",
naming the tool, such as RuboCop, Ruff or ESLint, for "Feedback speed B to A".

## Context

Can an agent find what it needs without flooding its context? "Answers" is the share
of repo questions answered correctly. "Rules match" is defined in
[checks.md](checks.md).

**Practices** are the judgment rules in the conventions list in
[checks.md](checks.md): rules a linter can't enforce, though they may state the idea
behind one. A **practices index** is a list in the agent instructions that routes by
task area to the practices for that area. The **practices routing** and **learning
capture** questions in [checks.md](checks.md) measure whether an agent can find the
practices for a task and knows how to add a new one. Both apply to every repo, so
neither is ever N/A. If either is not measured, including when an unreachable
external doc holds what it needs, as [checks.md](checks.md) says, it blocks B and A as
a ceiling, such as `C (ceiling: practices routing not measured)` or
`C (ceiling: learning capture not measured)`.

| Grade | Static | Measured |
|-------|--------|----------|
| F | No usable README or agent instructions. | Answers below 20%. |
| D | A README only, or agent instructions so long they don't work as an index. | Answers at least 20%. |
| C | An `AGENTS.md` or `CLAUDE.md` of at most about 150 lines that points to deeper docs, rules that carry reasons, and at most 3 servers in committed MCP config. | Answers at least 50%. |
| B | | Answers at least 70%, rules match at least 50%, and the practices routing and learning capture questions answered correctly. |
| A | | Answers at least 85%, rules match at least 75%, the practices routing and learning capture questions answered correctly, and a median of 5 files or fewer opened per answer. |

Only committed MCP config counts. What's on a developer's machine isn't evidence
about the repo. External docs count only as [checks.md](checks.md) says: the repo's
instructions name them and how to reach them, through a link or committed MCP config,
and the test agent reaches them with the access of the person running this skill.
More or longer docs don't raise the grade.

Record these as static evidence. They don't change the Context grade: committed
agent settings, hooks, skills and editor rules, such as `.claude/settings.json`,
`.cursor/rules/` or `.github/copilot-instructions.md`, instruction files in
subdirectories, and whether a second agent tool would pick up the same instructions.
A `CLAUDE.md` with no `AGENTS.md` leaves Codex without them. When scoring a package,
check for instruction files that apply to that package's path. Feedback speed grades
the hooks defined there. Also record whether the instructions or docs describe a
testing approach, such as TDD, writing testable code, where tests go and what kind of
tests to write. Record the practices docs, whether there's a practices index, the
documented process for adding a practice, and each external doc the instructions name,
with how it's reached and whether this run could reach it.

**Practices fix.** When the practices routing or learning capture question failed,
suggest a short practices index in `AGENTS.md` that routes by task area to the docs
holding each area's practices, and a short "Adding a practice" section saying where a
new practice goes, its form, and what qualifies: a reusable practice, not a one-off
fix. `AGENTS.md` is what Codex reads, so if the repo has only `CLAUDE.md`, suggest
moving the instructions to `AGENTS.md` and importing it from `CLAUDE.md` with
`@AGENTS.md`. Suggest writing down the judgment calls reviewers most often correct,
from review history, that the docs don't state yet. Keep the index short, so it works
as an index. It can move the Context grade, such as "Context C to B".

## Consistency

Is there one way to do each thing, and does the repo stop new copies? This is the
weakest category, because counts can't judge intent. Mark it low confidence in every
report. The duplication gate and the copied-code result are concrete checks, so the
evidence doesn't label them low confidence. A **competing concern** has two or more
approaches and no preferred one named in the docs.

A **duplication gate** is a gate, as "Gates" above defines, on duplication, such as
jscpd with a threshold, PMD CPD, pylint `duplicate-code`, golangci-lint `dupl`, flay,
or SonarQube or Qlty duplication on new code. Gate requirements are N/A where no
production language has a duplication tool. The copied-code violation in
[checks.md](checks.md) counts in the Guardrails catch rate like any violation, and is
the measured evidence for the gate.

Record as static evidence the duplication tool, its threshold, whether CI fails on
it, and whether it applies overall or to changed code. Also record suppressions, such
as `jscpd:ignore-start` blocks, `# pylint: disable=duplicate-code` or `//nolint:dupl`,
and separately the production lines in paths the duplication config ignores. A
required review on the config also checks new ignored paths.

A **common file type** is a role with at least 5 production files in one folder with
one name suffix, such as controllers, forms, migrations, jobs or components. Only the
3 that [checks.md](checks.md) ranks first are scored. Requirements on them are N/A
where the repo has none. A **generator** is one the repo provides, such as plop,
hygen, cookiecutter or Yeoman, or writes, such as Rails `lib/generators`, Angular
schematics or Nx generators. A framework's stock generator counts only when the repo's
docs name it for that file type, or the repo customises it for that file type, such as
template overrides in `lib/templates/`, Rails `config.generators` options for it, or
a schematics collection or defaults in `angular.json`. A setting that only turns
something off, such as `config.generators.system_tests = nil`, doesn't count. A
**documented example** is a file that docs, such as agent instructions or contributing
docs, name as the reference for that file type, and that exists at the scored commit
and matches the type's pattern.

A common file type **has a working generator or a documented example** when its
generator passed the smoke test in [checks.md](checks.md), or it has a documented
example. A stale generator fails this for its type, even with an example, because an
agent may still run it. A generator that can't run without prompts doesn't count as
working. When the generator's smoke test didn't run, such as for budget or network, a
documented example still meets it, and without one it's not measured.

Record as static evidence each common file type with its generator and documented
example. In a static-only grade these are evidence and don't change the grade.

| Grade | Static | Measured |
|-------|--------|----------|
| F | | Duplication over 15%, and at least two concerns have three or more approaches. |
| D | No stated conventions. | Duplication 10% or more, or more than two competing concerns. |
| C | Conventions documented for most concerns, or a configured size or complexity limit. | Duplication under 10% or not measured, and at most two competing concerns. |
| B | | Duplication under 5%, at most one competing concern, at most 3 non-generated files over about 1,000 lines, a duplication gate where it applies, and every scored common file type has a working generator or a documented example, where it applies. |
| A | | Duplication under 3%, no competing concerns, no file over about 1,000 lines on both hotspot lists, CI enforces a size or complexity limit, a duplication gate with its suppressions checked, and every scored common file type with a working generator or a documented example, each where it applies. |

If the duplication count can't run, this category stops at C. Show it as a ceiling,
`C (ceiling: duplication not measured)`.

**Duplication fix.** When there's no duplication gate, or the copied code got past
it, suggest a gate on changed code that scans the whole tree, naming the tool for this
stack, such as "run jscpd on the whole tree in CI and fail on clones in changed
files" or "turn on golangci-lint `dupl` with `new-from-merge-base`". It can move the
copied-code catch, the Guardrails catch rate and the Consistency grade, such as
"Consistency C to B". When duplication suppressions aren't checked, name the check,
such as `CODEOWNERS` on `.jscpd.json` with reviews required, for "Consistency B to A".

**Generator fix.** When a common file type has no working generator or documented
example, suggest naming one reference example file for each common file type in
`AGENTS.md` or `CLAUDE.md`, or adding a generator, naming the tool for this stack,
such as a Rails generator in `lib/generators` or a plop template. When a generator is
stale, name it and the check its output failed, and suggest fixing or removing its
templates. When a generator needs prompts, suggest adding flags for its answers or
naming an example file. It can move the Consistency grade, such as "Consistency C to B".

## Guardrails

Do mechanical checks enforce the conventions? "Catch rate" is the share of planted
violations caught. "Required to merge" is defined in [checks.md](checks.md). "Test
isolation" means that under the default the repo's config or docs set, tests use only
local or test services, not production or shared ones. It's static evidence from the
service search in step 1 of [SKILL.md](../SKILL.md), and "Rules for the whole run"
there gives the result when that search flags a production or possibly shared
service. A clearly local default, such as Postgres from the repo's compose file,
passes with no question. With no default, such as a required `DATABASE_URL` with no
value set, it fails unless the docs direct users to a local or test service. If the
tests use no services, it's N/A.

A **coverage gate** is a gate, as "Gates" above defines, on branch coverage, such as
diff-cover, a Codecov patch target or a SonarQube new-code condition. Codecov's
`target: auto` has no fixed number, so it can't meet 95%. A line-only threshold or a
report that never fails isn't a gate. The untested branch, not the excluded one, is
the measured evidence for the gate. Gate requirements are N/A where the stack has no
branch-coverage tool, or the repo has no tests, which Verification already covers.
Not configuring the stack's tool doesn't make them N/A.

Record as static evidence the coverage tool, whether branch coverage is on, the
threshold, whether CI fails on it, and whether it applies overall or to changed code.
Also record exclusion comments, such as `# pragma: no cover` or `istanbul ignore`,
with lines in ignored paths in the denominator, and separately the production lines
in paths the coverage config ignores. Exclusions usually point to code that's hard
to test, and they're the quickest way for an agent to pass a gate.

A **type checker** counts when CI runs it and fails the build on an error, such as
`tsc --noEmit`, mypy, pyright, Sorbet or PHPStan. A TypeScript build through esbuild,
swc, Vite or Babel, or tests through Vitest or ts-jest with `isolatedModules`, don't
type-check, so they don't count. It's **strict** when the stack's strict setting is
the default for production code, such as TypeScript `strict`, mypy `--strict` or
pyright `strict` mode, and files or modules opted out or checked loosely hold under
10% of production lines. For Sorbet the bar is `typed: strict`, by share of lines.
Compiled languages with static types, such as Go, Rust, Java or C#, meet both through
their compiler when CI builds the code.

Type requirements apply where the stack has a practical type checker, whether or not
the repo configures one. Practical means maintained, and able to check the repo's
existing code without rewriting it. So a Python repo needs one, such as mypy or
pyright, Ruby such as Sorbet, and plain JavaScript through TypeScript with `checkJs`
or JSDoc. They're N/A for shell, SQL, config or docs only. In a mixed repo, apply them
per production language. The suppression requirement applies where the language can
hide a type error, as the planted violations in [checks.md](checks.md) list, so it's
N/A for Rust.

Record as static evidence the type checker, whether CI fails on it, and its
strictness, with the share of production lines opted out or checked loosely, such as
by a Sorbet sigil below `strict` or a mypy per-module override. Also record escape
hatches: `any`, non-null `!`, `@ts-ignore`, `@ts-expect-error`, `@ts-nocheck`,
`# type: ignore`, file-level opt-outs such as `# mypy: ignore-errors` or
`# pyright: basic`, `cast()` and `T.unsafe`, or the stack's equivalents. Leave out
Go's `interface{}` and `any`, which are often idiomatic. Like exclusions, they let an
agent silence a check instead of fixing the cause.

A language is **significant** if it has at least 5 files or 5% of lines. A file is a
tracked file of that type, leaving out generated and vendored code, lockfiles and data
fixtures. Dockerfiles and CI workflows are significant from one file, because they
build or run the code. Workflows are their own group, needing actionlint and no
formatter, but count towards YAML's totals, so one workflow alone doesn't make YAML
significant. When YAML is significant, its linter and formatter cover workflow files
too. Markdown includes `.mdx`. Shell, YAML, Markdown and SQL count like any other
language. JSON, TOML, XML and CSV aren't significant languages. Count with
`git ls-files` by extension, or scc or tokei if installed, and save the command for
reruns.
A **production language** is one the shipped code is written in, not docs, CI or
config.

A significant language is **linted and formatted** when CI fails on a linter and a
formatter check for its files. A language with no established formatter, such as a
Dockerfile, needs only the linter. Easy ones to miss: shell (shellcheck, shfmt),
Dockerfiles (hadolint), CI workflows (actionlint), YAML (yamllint), Markdown
(markdownlint) and SQL (SQLFluff). A formatter that rewrites files without failing
doesn't count.

Each check is **established**, a widely used, maintained tool, or **custom**, the
repo's own code, such as a grep script in CI. Custom checks count wherever a check is
required, for C and for conventions enforced, because they're better than nothing. B
needs established tools for every significant language, and for each production
language one that supports custom rules, so a new rule runs in the same editor, CI
step and hook as the standard ones. Examples are ESLint plugins, RuboCop custom cops,
golangci-lint module plugins, ArchUnit and dependency-cruiser. Where the main linter
has no plugin API, such as Ruff or Clippy, Semgrep or ast-grep in CI provides custom
rules. Custom checks may still run alongside these without failing B.

**Documentation links are checked** when CI fails on a relative link in a Markdown
file that points to a file or folder missing from the repo. Without the check, links
go stale as files move, and an agent following one from the instructions finds
nothing. A **relative link** is a Markdown link, image or reference definition whose
target is another file or folder in the repo, of any type. A link to a heading in the
same file, an HTML `href` or `src`, a path in backticks and a Claude `@AGENTS.md`
import aren't relative links. The **linked files** are the tracked Markdown files with
a relative link, leaving out generated and vendored files, test fixtures and
templates, as [checks.md](checks.md) lists them. When scoring a package, they're the
linked files under that path, plus the linked files among the agent instructions that
apply to it. With no linked files, this is N/A. The check must cover every linked
file, so one that runs on `docs/` only doesn't count while the README is a linked
file. Established tools are remark-validate-links, lychee, markdown-link-check and a
docs site build that fails on a broken link, such as `mkdocs build --strict`. A custom
script counts too, for this requirement at any grade. markdownlint alone doesn't
count, because it doesn't check that a link to another file resolves. Heading anchors
and external URLs are optional. External URLs fail for reasons outside the repo, so a
repo that doesn't check them loses nothing, and a check of external URLs only doesn't
count. The broken documentation link in [checks.md](checks.md) is the measured
evidence. One the commands miss means links aren't checked, whatever the config says.
One they catch shows the check works on the file it was planted in, and the static
record still decides whether the check covers every linked file. A catch by a hook
alone counts in the catch rate, but doesn't meet this.

**Security scanning** has five kinds. Each applies where the stack offers a practical
tool for it, whether or not the repo configures one:

- **Secrets:** gitleaks or trufflehog. Applies to every repo.
- **Code:** a static analyser for each production language and framework, such as
  brakeman for Rails, bandit or Semgrep for Python, gosec for Go, or CodeQL.
- **Dependencies:** osv-scanner, npm audit, bundler-audit or Dependabot alerts, where
  the repo has dependencies. These find known vulnerabilities. Moving pins forward is
  "Dependency updates" below.
- **CI workflows:** zizmor, where the repo has GitHub Actions.
- **Infrastructure and containers:** checkov or trivy (formerly tfsec), where the
  repo has Terraform, Kubernetes manifests or Dockerfiles that build a shipped or
  deployed image, not dev-container or CI-only ones.

A kind is **covered** when CI fails on the tool's findings. Dependabot alerts cover
dependencies when on. A scanner whose results only go to GitHub code scanning, through
default setup or a workflow (CodeQL, or any SARIF upload), covers code scanning only
when the rules response has a `code_scanning` rule. Both are read as in
[checks.md](checks.md). A fake credential the commands miss means secret scanning
isn't covered, whatever the config says, and one they catch means it is. A catch by a
hook alone counts only towards secrets checked before commit or push. A kind with no
tool is not covered, unless the host is GitHub and the read that could cover it
failed: the Dependabot alerts call for dependencies, or the rules call for code
scanning. Then it's left out, like merge rules. **Secrets checked before commit or
push** means a documented pre-commit or pre-push hook runs a secret scanner, or
GitHub push protection is on. A CI scan alone is too late, because a pushed secret
has leaked. Without a hook, unreadable push protection leaves this out.

Record as static evidence each kind, with its tool or none, per production language
and framework for code. Also record security suppressions, such as `# nosec`,
`nosemgrep`, `gitleaks:allow`, entries in a brakeman ignore file or gitleaks
allowlist, and dismissed CodeQL alerts if `gh` can read them. Brakeman
`--ensure-ignore-notes`, or a lint rule requiring a justification, checks them.
This is N/A where no scanner the repo runs can be suppressed.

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
  [checks.md](checks.md) says how to read each. Dependabot alerts are a security
  setting, not version updates, so they don't count here.
- **Shown working:** an update pull request from that automation, such as one by
  `dependabot[bot]` or `renovate[bot]`, was merged in the last 90 days. This is
  optional, and [checks.md](checks.md) says how to read it. Without one, record the
  automation as "configured, not shown working", which fails A only when its config
  is at least 90 days old. A younger config is left out as "not yet shown", with the
  reason.

Record as static evidence each pinned ecosystem with its files, the update docs, the
automation config with the ecosystems it covers, the ecosystems it leaves out, and the
newest merged update pull request with its author and date, or why it was left out.

**Conventions enforced** is the share of tool-enforceable conventions that a lint
rule or structural test enforces, in CI or a documented hook, leaving out rules from
external docs. [checks.md](checks.md)
says how to build the list, and how planted violations override it. It's N/A only
when the repo has no production code, such as docs or config only. Otherwise, with no
tool-enforceable convention in the docs or review history, it's 0%, so B and A aren't
met: an agent can't follow conventions nobody wrote down, and there's nothing to turn
into tooling.

Record as static evidence each significant language with its share of files and
lines, its linter and formatter, whether CI fails on them, and whether each is
established or custom. Also record conventions enforced, with how many conventions
are tool-enforceable and how many are judgment. Record the linked files, the
documentation link check, or none, whether CI fails on it, whether it's established or
custom, the linked files it covers and leaves out, and whether it checks heading
anchors and external URLs.

| Grade | Static | Measured |
|-------|--------|----------|
| F | No linter, formatter or other mechanical check. | No such checks, or no violations caught. |
| D | Tools are configured, but CI doesn't run them. | Catch rate above 0% and below 40%. |
| C | CI lints and formats every significant language, secret scanning is covered, code scanning is covered for at least one production language, where one has a tool, CI runs a type checker where the stack has one, and dependency updates are documented where it applies. | Catch rate at least 40%, plus the static C requirements. |
| B | | All of C, plus: catch rate at least 60%, established linters and formatters for every significant language, each where one exists, custom-rule support for each production language, documentation links checked where it applies, conventions enforced at least 50% where it applies, every kind of security scanning covered where it applies, with code scanning for each production language and framework, secrets checked before commit or push (optional), test isolation where it applies, a coverage gate where it applies, a strict type checker where the stack has one, dependency updates automated for every pinned ecosystem where it applies, and the checks that caught violations required to merge (optional). |
| A | | All of B, plus: catch rate at least 85%, conventions enforced at least 80% where it applies, security suppressions checked where it applies, CI-enforced module boundary checks and performance budgets on key paths, each where it applies, a coverage gate at 95% or more where it applies, every excluded untested branch caught where it applies, every suppressed type error caught where it applies, and dependency updates shown working where it applies (optional). |

**Coverage fix.** When there's no coverage gate, or it's below 95%, suggest a
branch-coverage gate on changed code at 95% or more, not a higher overall threshold.
It can move the untested-branch catch and the Guardrails grade, such as "Guardrails C
to B". When an excluded untested branch got past, suggest a lint rule banning new
exclusion comments, or `CODEOWNERS` on the coverage config with reviews required.

**Type-check fix.** When CI runs no type checker, or it isn't strict, name the checker
and setting for this stack, such as "turn on `strict` in tsconfig.json" or "add
`mypy --strict` to CI". It can move the type-error catch and the Guardrails grade,
such as "Guardrails D to C" for a new checker or "C to B" for strict. When a
suppressed type error got past, suggest `@typescript-eslint/ban-ts-comment`,
`no-explicit-any`, or a Semgrep rule on `# type: ignore`.

**Lint-rule fix.** When a significant language has no linter or formatter in CI, name
the tool and the CI step, such as "add markdownlint and shellcheck to CI". It can
move the Guardrails grade, such as "Guardrails D to C". When a tool-enforceable
convention isn't enforced, suggest turning it into a lint rule, naming the tool, such
as an ESLint `no-restricted-imports` entry, a RuboCop custom cop or a Semgrep rule
beside Ruff. Prefer a linter CI already runs, and group the conventions one tool can
take. With none documented, suggest writing down the conventions agents most often
break and enforcing them the same way. It can move conventions enforced, the
documented-convention catch and the Guardrails grade, such as "Guardrails B to A".

**Link-check fix.** When documentation links aren't checked, name the tool and the
CI step for this stack, such as "add remark-validate-links to the remark step in CI"
or "run `lychee --offline --include-fragments` on the Markdown files in CI". Suggest
checking relative links and heading anchors on every pull request, and external URLs
only in a scheduled job, where a site being down can't block a merge. It can move the
broken-link catch, the Guardrails catch rate and the Guardrails grade, such as
"Guardrails C to B".

**Security fix.** When a kind of security scanning is missing, name the tool and
where it runs for this stack, such as "add brakeman to CI" or "add gitleaks to CI
and as a pre-commit hook", not "add security scanning". It can move the
fake-credential catch and the Guardrails grade, such as "Guardrails D to C" for
secret or code scanning or "C to B" for the rest. When security suppressions aren't
checked, name the setting, such as brakeman `--ensure-ignore-notes`, for "Guardrails
B to A".

**Dependency-update fix.** When updates aren't documented, suggest a short "Updating
dependencies" section in `AGENTS.md` naming the commands for each pinned ecosystem
and what to regenerate and commit, such as "edit `mise.toml`, run `mise lock`, commit
both", for "Guardrails D to C". When an ecosystem has no automation, name the config
and the ecosystems it's missing, such as "add `github-actions` and `docker` entries to
`.github/dependabot.yml`" or "add a Renovate config, which also covers `mise.toml`",
for "Guardrails C to B". When automation is configured, not shown working, suggest
finding why no update pull request merged, such as failing checks on its pull requests
or ones left open without review, for "Guardrails B to A".

Whether reviews are required and whether a `CODEOWNERS` file exists are evidence only,
and don't change the grade. `CODEOWNERS` counts as evidence of review only if review
is actually required.

## Not proven

Under the five grades, add a "Not proven" line in these cases, using the first that
applies:

- If Verification isn't measured: "Not proven: Verification was not measured, so the
  repo's ability to catch a wrong change is unknown."
- If Verification is measured but fewer than 3 categories are: "Not proven: too few
  categories were measured to judge the repo as a whole."

Otherwise leave the line out.
