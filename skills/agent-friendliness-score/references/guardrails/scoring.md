# Guardrails

Do mechanical checks enforce the conventions? "Catch rate" is the share of planted
violations caught. "Required to merge" is defined in [merge-rules.md](merge-rules.md). "Test
isolation" means that under the default the repo's config or docs set, tests use only
local or test services, not production or shared ones. It's static evidence from the
service search in step 1 of [SKILL.md](../../SKILL.md), and "Rules for the whole run"
there gives the result when that search flags a production or possibly shared
service. A clearly local default, such as Postgres from the repo's compose file,
passes with no question. With no default, such as a required `DATABASE_URL` with no
value set, it fails unless the docs direct users to a local or test service. If the
tests use no services, it's N/A.

A **coverage gate** is a gate, as "Gates" in [grading.md](../grading.md) defines, on branch coverage, such as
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
hide a type error, as the planted violations in [planted-violations.md](planted-violations.md) list, so it's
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

**Security scanning** has five kinds. Each applies where the stack offers a practical
tool for it, whether or not the repo configures one:

- **Secrets:** gitleaks or trufflehog. Applies to every repo.
- **Code:** a static analyser for each production language and framework, such as
  brakeman for Rails, bandit or Semgrep for Python, gosec for Go, or CodeQL.
- **Dependencies:** osv-scanner, npm audit, bundler-audit or Dependabot alerts, where
  the repo has dependencies. These find known vulnerabilities. Moving pins forward is
  [Dependency updates](dependency-updates.md).
- **CI workflows:** zizmor, where the repo has GitHub Actions.
- **Infrastructure and containers:** checkov or trivy (formerly tfsec), where the
  repo has Terraform, Kubernetes manifests or Dockerfiles that build a shipped or
  deployed image, not dev-container or CI-only ones.

A kind is **covered** when CI fails on the tool's findings. Dependabot alerts cover
dependencies when on. A scanner whose results only go to GitHub code scanning, through
default setup or a workflow (CodeQL, or any SARIF upload), covers code scanning only
when the rules response has a `code_scanning` rule. Both are read as in
[security-settings.md](security-settings.md), the rules from
[merge-rules.md](merge-rules.md). A fake credential the commands miss means secret scanning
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

**Conventions enforced** is the share of tool-enforceable conventions that a lint
rule or structural test enforces, in CI or a documented hook, leaving out rules from
external docs. [conventions.md](conventions.md)
says how to build the list, and how planted violations override it. It's N/A only
when the repo has no production code, such as docs or config only. Otherwise, with no
tool-enforceable convention in the docs or review history, it's 0%, so B and A aren't
met: an agent can't follow conventions nobody wrote down, and there's nothing to turn
into tooling.

Record as static evidence each significant language with its share of files and
lines, its linter and formatter, whether CI fails on them, and whether each is
established or custom. Also record conventions enforced, with how many conventions
are tool-enforceable and how many are judgment.

"Documentation links checked" is defined under "Grading" in
[documentation-links.md](documentation-links.md), and dependency updates
"documented", "automated" and "shown working" under "Grading" in
[dependency-updates.md](dependency-updates.md).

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

**Security fix.** When a kind of security scanning is missing, name the tool and
where it runs for this stack, such as "add brakeman to CI" or "add gitleaks to CI
and as a pre-commit hook", not "add security scanning". It can move the
fake-credential catch and the Guardrails grade, such as "Guardrails D to C" for
secret or code scanning or "C to B" for the rest. When security suppressions aren't
checked, name the setting, such as brakeman `--ensure-ignore-notes`, for "Guardrails
B to A".

Whether reviews are required and whether a `CODEOWNERS` file exists are evidence only,
and don't change the grade. `CODEOWNERS` counts as evidence of review only if review
is actually required.
