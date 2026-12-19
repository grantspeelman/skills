# Fresh-agent checks (Context)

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
type in the ranking in [Generators](../consistency/generators.md). The key names its generator command or its
documented example, as [scoring.md](../consistency/scoring.md) defines them, whether or not the smoke
test later passes, because this tests whether an agent can find the starting point.
With both, either answer is correct. With neither, keep the question and say so in the
key. Then no answer is correct, including choosing an existing file to copy. On a
rerun, X is the first of the saved 3; if it was replaced, the report names the
question as replaced.

Both practices questions use the **practices hotspot**: the first hotspot that is
source code, skipping lockfiles, changelogs and manifests. If no hotspot is source
code, use the first hotspot. If the hotspot list wasn't built, because the repo has no
tests, build it now with the `git log` command in "Writing them" in [seeded-bugs.md](../verification/seeded-bugs.md). Either way, if the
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
on the allowlist from step 1 of [SKILL.md](../../SKILL.md) count. The allowlisted docs
include pages under the same URL path prefix, or in the same space, such as a Notion
or Confluence space, that they link to directly or through other such pages. Never the
repo's own hosting pages. Both you and the test agent use the access of the person
running this skill: their web access, or an MCP server already connected in this
session. Never start a server from the scored repo's config, so a committed server
that isn't connected leaves its docs unreachable. If a key relies on a doc the test
agent can't reach, that question is not measured and leaves the answers share, unless
the answer is correct without it; then it counts as measured. Record unreachable or
unnamed external docs as static evidence only. If you couldn't reach one,
[Conventions](../guardrails/conventions.md) says which questions are not measured.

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
