---
name: orchestrate
description: >-
  Act as the orchestrator for delivering a Markdown plan of slices with
  dependencies (such as one written by decompose). Builds the slice graph,
  starts each slice, or a parallel split of one, in its own new session with a
  self-contained brief, reserves shared IDs so parallel sessions don't collide,
  checks merges itself before starting dependent slices, and reports status
  after each event. It never changes the repo itself. With remote-session tools
  it starts the sessions; without them it writes the briefs for the user to
  paste.
disable-model-invocation: true
argument-hint: "[plan-file]"
---

# Orchestrate a plan

Turn this session into the orchestrator for one plan. Each slice is built in a
separate session that the user works in until it's done. You pick what runs
when, write each session's brief, keep parallel sessions out of each other's
way, and tell the user where things stand. You don't change the repo: no
commits, no branches, no plan edits. Sessions tick the plan themselves.

The plan file is the argument (`/orchestrate plans/foo.md` in Claude Code,
`$orchestrate plans/foo.md` in Codex). If none was given, look for plan files
(for example under `plans/`) and ask which one. Any Markdown plan of slices
with dependencies works. Plans from decompose fit best: slices written as
`- [ ] **S1: name**` with Aim, Areas, Done check and Depends on, spikes, a
Decisions table (D1, D2, ...) and a Change log.

## Two modes

Check which tools you have before doing anything else.

- **Remote sessions.** You have the claude-code-remote MCP tools (they appear
  as `mcp__claude-code-remote__*`): `create_session`, `send_message`,
  `get_session`, `list_sessions`, `list_environments`. You start each session
  and sessions message you back.
- **Manual.** You don't have them (Codex, or Claude Code without those tools).
  Everything else stays the same, but for each session you write the brief
  as one copyable block, and the user starts a new session with it and tells
  you the PR numbers and merges. Leave out the parts of the brief about
  messaging the orchestrator and ask the session to tell the user instead.

In both modes, check merges yourself with `gh` or git (see step 6).

## 1. Read

- The plan, all of it: which slices are ticked, the dependencies, spikes and
  their findings, decisions, open questions.
- The repo's agent rules (`AGENTS.md`, `CLAUDE.md` or similar), a design
  principles doc if there is one, and how CI and PRs work (workflow files,
  the PR template).
- Anything the plan links to that a slice will need.

Missing pieces are fine. Note what isn't there (no design doc, no decisions
table) and work with what is. Take the owner and repo from
`git remote get-url origin`, then find the default branch with
`gh api repos/<owner>/<repo> --jq .default_branch` (without `gh`,
`git symbolic-ref refs/remotes/origin/HEAD`). Below, `<default>` is that
branch. Use only `gh api` (REST): porcelain commands like `gh pr view` can be
refused in cloud sessions.

## 2. Align with the user

Restate the job in two or three sentences: which plan, that you'll only
orchestrate, and what done means (normally every slice merged). Then ask what
the plan and repo don't answer, one question at a time, multiple choice with
your recommendation first (`AskUserQuestion` in Claude Code, a numbered list
elsewhere). Skip anything the user has already said. The usual ones:

1. **How a slice lands before dependents start.** PR to `<default>`, the user
   merges, then dependents start (recommended: simple, and each session starts
   from a real `<default>`). The alternative is stacked branches (see below),
   which is faster but means merging each parent into its child as the chain
   lands.
2. **Parallelism.** You choose the waves (recommended), or the user approves
   each wave first.
3. **How each session begins.** Start straight away, but open by aligning with
   the user on goal and outcome, then decide the implementation within the
   design principles (recommended). The alternative is a session that waits
   for the user's go before doing anything.
4. **Where sessions run** (remote mode only). Call `list_environments` and
   offer the ones that fit; a project's own environment, whose network
   allowlist suits it, is usually right.

Read the answers back in a few lines and get a yes before starting anything.

## 3. Plan the waves

Track each slice as one of: not started, running, running early (see below),
PR open, merged, merged with a check pending, or merged with a tick pending
(see step 6). Build waves from merge status, not ticks: a slice is ready when
every slice it depends on is merged (or, for starting only, when just its
final check needs that slice; see below). Spikes count as slices. Show the
graph as a small ASCII sketch:

```text
S1 ──┬── S2 ──┬── S4
     └── S3 ──┘

wave 1: S1
wave 2: S2, S3 (parallel)
wave 3: S4
```

A slice can often start before a slice it depends on has merged, when it
doesn't need that slice's code to build and test, only for its final
end-to-end or manual check. For example, S7 (update and remove) can run
alongside S6b (store page served) when only S7's "removed from the store
page" check needs S6b. Count that dependency as met for starting but not for
merging, and put the order in the brief: build and test now, merge
`<default>` into its branch once the other slice has merged, then run the
final check before its own PR is merged.

Split a slice into parallel sessions only when the parts touch different files
and neither needs the other's code to make progress. Keep splits coarse. A
foundation slice whose parts would block each other stays whole. Name the
parts (S2a, S2b). Only the last part to merge ticks the slice, and its
dependents wait for every part.

Whenever a session will run at the same time as others (a wave, or a slice
started mid-wave once it's unblocked), look for **shared sequential IDs** that
two sessions might both take next: decision numbers in the plan's table,
migration numbers, ADR numbers and the like. Reserve a separate range for each
session when you start it and put it in its brief (for example D27 to D29 for
S6b, D30 to D33 for S7). Don't tell a session to take the next free number
when it merges `<default>` into its branch: a parallel session can take that
number first, and then it has to renumber again. A new range must not overlap
any range held by a slice that hasn't merged yet (running or PR open),
including ones started in earlier waves.

## 4. Start sessions

Write one brief per session from
[references/session-brief.md](references/session-brief.md). Each brief has to
stand alone, because the session starts with nothing but the repo and the
brief.

In remote mode, first get your own session id with `get_session` (no id). Then
call `create_session` per session with:

- `source_url`: `https://github.com/<owner>/<repo>`. Don't use the output of
  `git remote get-url`, which can be a local proxy URL in cloud sessions.
- `environment_id`: the environment chosen in step 2
- `title`: the slice, for example `S2: import CSV`
- `tags`: the slice id (and a tag for the plan, so they group together)
- `prompt`: the brief
- `source_revision`: only for stacked branches (below)

In manual mode, give the user each brief in its own fenced block, labelled
with the slice, and say which can start now.

## 5. Report

After starting sessions and after each event, give the user a short status:

```text
Merged:   S1 (#12)
Running:  S2 (session "S2: import CSV"), S3
Early:    S4 (if only its final check needs S2 and S3; merges after them)
Next:     S4's final check once S2 and S3 merge
You:      merge #14 when CI is green, then tell me · run the phone check in S3
```

The "You" line matters most: it's usually a PR to merge or a check only the
user's own machine or phone can do. Ask the user to tell you after merging,
since a session may not notice the merge on its own.

Then end your turn. Don't poll or sleep. Sessions message you, or the user
comes back, and that wakes you. Whenever you wake, check every open slice PR
with `gh api repos/<owner>/<repo>/pulls/<n> --jq '.state, .merged'`, and see
each session's status with `list_sessions` (`children: true`) or
`get_session`.

## 6. When a slice merges

1. **Check it yourself.** Don't trust the message alone:
   `gh api repos/<owner>/<repo>/pulls/<n> --jq .merged` should print `true`.
   Without `gh`, run `git fetch origin` and
   `git log origin/<default> -E --grep '#<n>([^0-9]|$)'`, which matches both
   a squash commit's `(#<n>)` and a merge commit's `Merge pull request #<n>`.
2. **Note its state.** Merged and ticked; merged with a check pending when
   its manual checks can't run until a later slice lands; or, for a split
   part, merged with a tick pending while other parts are still open.
   Dependents wait on merges, not ticks (for a split slice, on every part).
   For a check pending, put a line in the later slice's brief telling that
   session to remind the user to run the check and to tick the earlier slice
   in the later slice's PR. For a tick pending, tell the remaining parts
   (with `send_message`, or via the user) that the last one to merge ticks
   the slice in its PR.
3. **Tell running sessions that touch the same code to merge `<default>`
   into their branch** (with `send_message`, or in manual mode via the
   user). Pass on any change to their reserved IDs.
4. **Tell any slice that started early on this one** (step 3), whatever code
   it touches, that it can now merge `<default>` into its branch, run its
   final check and finish.
5. **Start what's now unblocked** (step 4) and report (step 5).

## Stacked branches

If the user chose stacked branches, a dependent with one parent starts once
that parent's PR is open with CI green, not once it merges. Pass
`source_revision` set to the parent's branch (in manual mode, tell the user
which branch to start from), and tell the session in its brief to base its PR
on that branch. A dependent with more than one parent waits for its parents to
merge, since `source_revision` takes a single branch. The user merges in chain
order, parent first. After each parent merges, tell the child session (or the
user) to retarget its PR to `<default>` and merge `<default>` into its
branch: GitHub only retargets on its own when the merged branch is deleted.
Step 6 then applies as each one lands.

## When things change

- **Collision anyway.** If two sessions took the same ID, the second to merge
  renumbers. Give it a fresh range that no unmerged slice holds and `<default>`
  doesn't already use.
- **The plan needs revising** (a spike changed the picture, a slice turned out
  wrong). Don't edit it. Suggest a session that runs decompose's revise mode
  (if available) or revises the plan by hand, and re-read the plan once that
  merges.
- **A session is stuck or went off scope.** Tell the user what you saw and
  suggest a correction to send it. Don't start a replacement without asking.

## Done

You're done when every slice is merged and none has a check or tick still
pending.
Give a final report: each slice with its PR, any slice left unticked and why,
and open questions still in the plan.
