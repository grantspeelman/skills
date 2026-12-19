# Generators (Consistency)

**Common file types.** In step 1 of [SKILL.md](../../SKILL.md), group production files
with `git ls-files` by one folder and one name suffix, such as `app/controllers/` and
`_controller.rb`, subfolders included, never a catch-all such as `src/**/*.ts`. Each
group with at least 5 files is a common file type. Rank them by their files' summed
change count from the hotspots' `git log` command in "Writing them" in [seeded-bugs.md](../verification/seeded-bugs.md), then by file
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
