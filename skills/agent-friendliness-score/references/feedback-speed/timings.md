# Timings (Feedback speed)

- **Full run:** the second baseline, so caches don't distort it, or the first if the
  second was skipped. Record install time separately.
- **One test file:** time a typical file, using the documented way if there is one.
- **Relevant tests:** take a production file from the hotspots and time the tests
  covering it, skipping files this run can't cover, both as "Writing them" in
  [seeded-bugs.md](../verification/seeded-bugs.md) lists them. If the repo can't run only those,
  this time is the full run.
- **Local flakes:** tests that differed across the two baselines.

With `gh` and GitHub Actions, run this from the scored repo:

```bash
gh run list --workflow <main workflow> --branch <default branch> --limit 50 \
  --json conclusion,attempt,startedAt,updatedAt
```

CI time is the median duration of successful runs. Treat the share of runs with
`attempt` above 1 as the flaky rate. Without `gh`, or on another CI system, both
are optional and left out, as [grading.md](../grading.md) explains.
