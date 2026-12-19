# Verification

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
code the commands that ran exercise, as [seeded-bugs.md](seeded-bugs.md) says. The evidence
lists that command as not measured, and names the files the run couldn't cover.

A mutation score the repo already reports, from a run in the last 30 days, is
supporting evidence. If it disagrees with the catch rate, report both, and the
catch rate decides. If seeded bugs did not run, it counts as the measured result:
at least 80% is a B, at least 60% a C, and anything lower a D.
