---
name: decompose
description: Turn a fuzzy goal or idea into an agreed, executable plan for the current repo. Reads the repo first (assumes nothing about it), interviews the user one question at a time, then writes a plan of thin vertical slices with runnable done checks to a Markdown file. Use when the user says /decompose (or $decompose in Codex), "turn this idea into a plan", "break this down", "help me scope this", or brings a vague goal they want to work on in a repo. Also use to revise an existing plan file after work has started. It's for goals that should end in a sliced, executable plan; if the goal or outcome itself is unclear, get-aligned (if available) settles that first, then decompose cuts the slices.
---

# Decompose

Turn one large, vague goal into a small set of precise decisions and an ordered plan a coding agent can execute, with a human reviewing.

Decomposition is the work you do before you draw boxes and arrows. This skill produces the problem and the plan. It is **not** system design, and it does **not** write code, Gherkin or tickets.

If the user's goal itself is still unsettled and the get-aligned skill is available, run it first and carry its settled outcome in. Don't re-ask what it settled. Otherwise step 3's light framing covers it.

## Principles

- **Facts are yours, decisions are the user's.** Never ask the user something the repo can answer. Look first.
- **Assume nothing about the repo.** No assumed language, framework, layout, test runner or conventions. Everything comes from what you read.
- **Problem before plan.** Understand the outcome and the real problem behind the ask before cutting slices. The ask is often a symptom.
- **Mark every guess.** Anything not stated by the user or shown by the repo is labelled as an assumption.
- **Stop at the plan.** The session ends when the user confirms the plan and the file is written. Do not start implementing.

## Workflow

### 0. Check for an existing plan

If the user points at an existing plan file, or one exists for this goal, switch to **Revise mode** (see below). If they didn't point at a file but existing plans might match, list the candidates and ask which, if any, is this goal's plan before switching. Never assume.

### 1. Orient in the repo (quick pass)

Before asking anything, read just enough to know what you're working in:

- README and any top-level docs
- Agent instruction files if present (for example `CLAUDE.md`, `AGENTS.md`, `.cursorrules`, `.github/copilot-instructions.md`)
- Manifests and lockfiles (whatever exists: `package.json`, `Gemfile`, `pyproject.toml`, `go.mod`, `Cargo.toml`, etc.)
- How tests, builds and linting run: scripts, Makefile, CI config
- Top-level folder layout
- Where the repo keeps docs, plans, ADRs or RFCs, if anywhere

Record the **real commands** for test, build and lint. You will need them for done checks. If you can't find a command, note it as an open question rather than inventing one.

### 2. Goal-targeted dig

Read only the code and docs the goal touches: the entry points, models, screens or modules it will change, and their existing tests. Follow references as far as needed to understand current behaviour, no further.

Summarise for yourself: what exists today, what the goal changes, and what you still can't tell from the code.

### 3. Interview

Ask only what the repo couldn't answer. Scale the depth to how fuzzy the goal is.

**Always pin down (light framing):**

- The outcome: what's different, for whom, when this is done
- The real problem behind the ask
- What "done" looks like, ideally something observable
- Hard constraints: deadlines, things that must not change, compatibility

Go deeper (who's affected, what's been tried, cost of getting it wrong) only when the goal is very vague.

**Interview rules:**

- One question per turn. Never stack questions.
- Put the questions most likely to reshape the plan first.
- Each question: short context and trade-off, then 2 to 4 distinct options with your recommendation first, labelled **(Recommended)** with a one-line reason. Free-text answers are always allowed. Use a multiple-choice tool if the environment has one; otherwise a numbered list.
- Questions that ask the user to produce something (a name, a threshold) stay as plain prose.
- Number questions continuously (Q1, Q2, ...).
- Settled is settled: never re-ask a decision. If a later answer conflicts with an earlier one, surface the conflict and ask which holds.
- "Whatever you think" settles it with your recommendation; record it as **delegated**.
- **"I don't know":** record an open question with who could answer it, proceed on a clearly marked assumption, and later flag the slices that depend on it. Don't stop.
- **Soft cap of about 10 questions.** When you reach it, offer to stop and record the remaining branches as open questions.

### 4. Decompose

Build the plan's core sections (see template). Then walk this checklist and add a section **only when it applies** to this goal:

| Card | Prompt |
|---|---|
| Requirements | What must be true to count as solved? |
| Actors | Who or what touches this, and how often? |
| Data flow | What data exists, and where does it originate? |
| Boundaries | What do we own, and what do we depend on? |
| Interfaces | The seams: APIs, screens, contracts, CLIs. |
| Decisions | The forks we actually have to resolve. |
| Trade-offs | The cost we're consciously paying. |
| Failure handling | How does it degrade, and who notices? |
| Execution order | What ships first, and why? |

### 5. Cut slices

- **Thin vertical slices.** Each delivers a small working piece end to end, not a layer.
- **Slice 1 is the thinnest path that proves the idea.**
- Each slice is small enough for one coding-agent session.
- Each slice has: **aim**, **likely files or areas**, **done check**, **depends on**.
- **Done checks are runnable or observable**, using the repo's own commands found in step 1 (a test to run, a command and its expected result, a concrete thing to see). Never "works well" or "is clean".
- **Spike slices** are allowed only for the riskiest unknown that blocks slicing. Timebox it, make its output a written finding (not code to keep), and mark the slices that depend on it.
- Flag slices that rest on an assumption.

### 6. Read-back and confirm

Read back the settled decisions (each with what it was chosen over, delegated ones flagged), the assumptions, and the slice list. If the environment can render diagrams and there are more than about five decisions, add a simple visual of the slices or flow, in addition to the text, never instead.

Get the user's **explicit yes**. Adjust and re-read if they change anything.

### 7. Write the plan and stop

Choose the location:

- If the repo has a convention for plans specifically, follow it. A general docs, ADR or RFC folder doesn't count.
- Otherwise use `plans/<slug>.md`, where `<slug>` is a short kebab-case name for the goal.
- If the chosen file already exists and isn't the plan being revised, don't overwrite it. Pick a different slug and say so, or ask the user.

The plan is meant to live in the repo and be committed with the work, so ticked slices track progress. Don't commit it yourself unless the user asks.

Write the file using the template, tell the user the path, and **stop**. Do not begin slice 1.

## Revise mode

When run on an existing plan file:

1. Read the plan, including which slices are ticked.
2. Re-check the repo areas the remaining slices touch; note what has changed.
3. Ask the user what's new (one question at a time, same rules), only where the repo and plan can't tell you.
4. Update the plan: say what moves and what stays, re-cut remaining slices if needed, never untick completed ones.
5. Add an entry to the **Change log**, read back the changes, get an explicit yes, then write.

## Plan template

```markdown
# <Goal title>

**Status:** Agreed · **Last revised:** <date>

## Outcome
<One or two sentences: what's different, for whom, when this is done.>

**Real problem:** <the problem behind the ask>

**Done when:** <observable end state>

## Repo context
- Stack and layout: <what was found, not assumed>
- Commands: test `<cmd>` · build `<cmd>` · lint `<cmd>`
- Relevant areas: <paths and what they do today>

## Requirements and constraints
- <must be true>
- <must not change>

## Decisions
| # | Decision | Chosen | Over | Who |
|---|---|---|---|---|
| D1 | <fork> | <choice> | <alternatives> | User / Delegated |

## Assumptions and risks
- **[A1]** <assumption> (affects slices: S2, S3)
- **Risk:** <what could go wrong> → <mitigation>

<!-- Optional sections from the checklist go here only when they apply:
     Actors, Data flow, Boundaries, Interfaces, Trade-offs, Failure handling.
     Execution order is the order of the Slices, not a separate section. -->

## Slices
- [ ] **S1: <name>** (thinnest path that proves the idea)
  - Aim: <what works after this slice>
  - Areas: <likely files or modules>
  - Done check: `<command>` <expected result> / <what to observe>
  - Depends on: none
- [ ] **S2: <name>**
  - Aim:
  - Areas:
  - Done check:
  - Depends on: S1 · rests on [A1]
- [ ] **Spike S3: <question>** (timebox: <duration>)
  - Output: a written finding in this file, no code kept
  - Unblocks: S4

## Open questions
| Question | Why it matters | Who can answer | Blocks |
|---|---|---|---|
| <question> | <impact> | <person or role> | S2 |

## Change log
- <date>: Plan agreed.
```

## Don'ts

- Don't ask for facts the repo can answer.
- Don't assume a stack, framework or folder layout.
- Don't design architecture beyond what the slices need.
- Don't write Gherkin, tickets or code.
- Don't present an assumption as a fact.
- Don't write the plan file before the user's explicit yes.
- Don't start executing slices.
