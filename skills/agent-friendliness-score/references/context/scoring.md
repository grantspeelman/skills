# Context

Can an agent find what it needs without flooding its context? "Answers" is the share
of repo questions answered correctly. "Rules match" is defined in
[fresh-agent-checks.md](fresh-agent-checks.md).

**Practices** are the judgment rules in the conventions list in
[conventions.md](../guardrails/conventions.md): rules a linter can't enforce, though they may state the idea
behind one. A **practices index** is a list in the agent instructions that routes by
task area to the practices for that area. The **practices routing** and **learning
capture** questions in [fresh-agent-checks.md](fresh-agent-checks.md) measure whether an agent can find the
practices for a task and knows how to add a new one. Both apply to every repo, so
neither is ever N/A. If either is not measured, including when an unreachable
external doc holds what it needs, as [conventions.md](../guardrails/conventions.md) says, it blocks B and A as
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
about the repo. External docs count only as [fresh-agent-checks.md](fresh-agent-checks.md) says: the repo's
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
