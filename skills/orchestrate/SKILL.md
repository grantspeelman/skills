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
`$orchestrate plans/foo.md` in Codex). If none was given,
look for plan files (for example under `plans/`) and ask which one. Any
Markdown plan of slices with dependencies works. Plans from decompose fit best:
slices written as `- [ ] **S1: name**` with Aim, Areas, Done check and Depends
on, spikes, a Decisions table (D1, D2, ...) and a Change log.

## Two modes

Check which tools you have before doing anything else.

- **Remote sessions.** You have the remote-session tools (`create_session`,
  `send_message`, `get_session`, `list_sessions`, `list_environments`). You
  start each session and sessions message you back.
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
  branch protection hints, the PR template).
- Anything the plan links to that a slice will need.

Missing pieces are fine. Note what isn't there (no design doc, no decisions
table) and work with what is. Find the repo's owner and name from
`git remote get-url origin`.

## 2. Align with the user

Restate the job in two or three sentences: which plan, that you'll only
orchestrate, and what done means (normally every slice merged). Then ask what
the plan and repo don't answer, one question at a time, multiple choice with
your recommendation first (`AskUserQuestion` in Claude Code, a numbered list
elsewhere). Skip anything the user has already said. The usual ones:

1. **How a slice lands before dependents start.** PR to main, the user merges,
   then dependents start (recommended: simple, and each brief starts from a
   real main). The alternative is stacked branches, which is faster but means
   rebasing chains.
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

Build the dependency graph from the unticked slices, spikes included. A wave is
every slice whose dependencies are all merged. Show it as a small ASCII graph:

```
S1 ──┬── S2 ──┬── S4
     └── S3 ──┘

wave 1: S1
wave 2: S2, S3 (parallel)
wave 3: S4
```

Split a slice into parallel sessions only when the halves touch different
files and neither needs the other's code to make progress. Keep splits coarse.
A foundation slice whose halves would block each other stays whole.

Before a wave with more than one session, look for **shared sequential IDs**
that two sessions might both take next: decision numbers in the plan's table,
migration numbers, ADR numbers and the like. Reserve distinct ones for each
session up front (for example D12 to D14 for one session, D15 to D17 for the
other) and put them in each brief.

## 4. Start the wave

Write one brief per session from
[references/session-brief.md](references/session-brief.md). Each brief has to
stand alone, because the session starts with nothing but the repo and the
brief.

In remote mode, first get your own session id with `get_session` (no id). Then
call `create_session` per session with:

- `source_url`: the repo's URL
- `environment_id`: the environment chosen in step 2
- `title`: the slice, for example `S2: import CSV`
- `tags`: the slice id (and a tag for the plan, so they group together)
- `prompt`: the brief

In manual mode, give the user each brief in its own fenced block, labelled
with the slice, and say which can start now.

## 5. Report

After each wave starts and after each event, give the user a short status:

```
Merged:   S1 (#12)
Running:  S2 (session "S2: import CSV"), S3
Next:     S4 once S2 and S3 merge
You:      merge #14 when CI is green · run the phone check in S3's session
```

The "You" line matters most: it's usually a PR to merge or a check only the
user's own machine or phone can do.

Then end your turn. Don't poll or sleep. Sessions message you (or the user
comes back), and that wakes you. When you want to check, `get_session` or
`list_sessions` shows each session's status.

## 6. When a slice merges

1. **Check it yourself.** Don't trust the message alone:
   `gh api repos/<owner>/<repo>/pulls/<n> --jq .merged` should print `true`.
   Without `gh`, `git fetch origin` and check the merge commit is on main. Also
   check the slice is ticked in the plan on main.
2. **Tell running sessions that touch the same code to rebase** (with
   `send_message`, or in manual mode via the user). Pass on any change to
   their reserved IDs.
3. **Start what's now unblocked** (step 4) and report (step 5).

If a slice's manual checks can't run until a later slice lands, it merges with
its box unticked. Note that, and put a line in the later slice's brief telling
that session to remind the user to run the check and then tick both.

## When things change

- **Collision anyway.** If two sessions took the same ID, the second to merge
  renumbers. Tell it which numbers to use.
- **The plan needs revising** (a spike changed the picture, a slice turned out
  wrong). Don't edit it. Suggest a session that runs decompose's revise mode
  (if available) or revises the plan by hand, and re-read the plan once that
  merges.
- **A session is stuck or went off scope.** Tell the user what you saw and
  suggest a correction to send it. Don't start a replacement without asking.

## Done

When every slice is merged and ticked, give a final report: each slice with
its PR, anything left unticked and why, and open questions still in the plan.
