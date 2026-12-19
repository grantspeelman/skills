# Consistency

Is there one way to do each thing, and does the repo stop new copies? This is the
weakest category, because counts can't judge intent. Mark it low confidence in every
report. The duplication gate and the copied-code result are concrete checks, so the
evidence doesn't label them low confidence. A **competing concern** has two or more
approaches and no preferred one named in the docs.

A **duplication gate** is a gate, as "Gates" in [grading.md](../grading.md) defines, on duplication, such as
jscpd with a threshold, PMD CPD, pylint `duplicate-code`, golangci-lint `dupl`, flay,
or SonarQube or Qlty duplication on new code. Gate requirements are N/A where no
production language has a duplication tool. The copied-code violation in
[planted-violations.md](../guardrails/planted-violations.md) counts in the Guardrails catch rate like any violation, and is
the measured evidence for the gate.

Record as static evidence the duplication tool, its threshold, whether CI fails on
it, and whether it applies overall or to changed code. Also record suppressions, such
as `jscpd:ignore-start` blocks, `# pylint: disable=duplicate-code` or `//nolint:dupl`,
and separately the production lines in paths the duplication config ignores. A
required review on the config also checks new ignored paths.

A **common file type** is a role with at least 5 production files in one folder with
one name suffix, such as controllers, forms, migrations, jobs or components. Only the
3 that [generators.md](generators.md) ranks first are scored. Requirements on them are N/A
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
generator passed the smoke test in [generators.md](generators.md), or it has a documented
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
