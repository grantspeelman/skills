# Session brief template

Fill in every `<...>` and delete lines that don't apply. Name exact files and
sections rather than "the relevant docs": the session starts cold and can't
ask you what you meant. Keep it to what this slice needs.

In manual mode, drop the "Orchestrator" line and replace every "message the
orchestrator" with "tell the user".

```markdown
# <Slice id>: <slice name>

You're building one slice of the plan in `<plan path>`. An orchestrator
session started you and is tracking the whole plan; it won't change the repo.
Orchestrator: session `<orchestrator session id>`.

## Read first
- `<AGENTS.md / CLAUDE.md>`: the repo's rules for agents. Follow them.
- `<plan path>`: the Outcome, slice <id>, and decisions <D-ids that matter>.
- `<design principles doc>`: your implementation choices must stay within it.
- <Spike findings or earlier slices' PRs this slice builds on.>

## Start by aligning
Before writing code, align with the user on this slice's goal and outcome
(use the get-aligned skill if it's available). After that, the implementation
is yours to decide, as long as it doesn't break the design principles.

## Scope
- Aim: <from the plan>
- Done check: <from the plan>
- Not yet: <what later slices build; don't start on it>
- Manual checks the user runs on their own machine or phone:
  <exact commands or steps, and what they should see>
- <If an earlier slice merged with a check pending on this one: remind the
  user to run <check>, and tick <earlier slice id> in your PR once it passes.>
- <If this slice started before <slice id> merged: build and test now, then
  open the PR as a draft and say in it that it waits for <slice id>. Once
  you're told <slice id> has merged (by the orchestrator, or the user in
  manual mode), merge `<default>` into your branch, run <final check>, then
  mark the PR ready and message the orchestrator.>

## Running alongside other sessions
- <Other slice id> (session "<title>") is working in <files or areas>. Stay
  out of those, and if you must touch them, keep the change small and say so
  in your PR.
- Shared numbers reserved for you: <decisions D12 to D14, migration 0042,
  ...>. Use only these. Once CI is green and before the PR is merged, merge
  `<default>` into your branch and check nobody else merged the same numbers;
  if they did, message the orchestrator and ask for a fresh range rather
  than taking the next free number.

## Finishing
1. Tick `<slice id>` in `<plan path>` in the same PR. <For a split part:
   only tick it if every other part (<S2a, S2b>) has merged.> If its manual
   checks can't run until a later slice lands, leave it unticked and say why
   in the PR.
2. Open a PR to <`<default>` / the parent branch `<branch>` (stacked)> and
   get CI green. The user merges it; don't merge it yourself.
3. If you have `subscribe_pr_activity`, subscribe to your PR so its merge
   wakes you.
4. Message the orchestrator (`send_message` to `<orchestrator session id>`)
   when the PR is ready for review, with its number, and again once it's
   merged.
```
