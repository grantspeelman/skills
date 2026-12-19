# Merge rules (Guardrails, optional)

A check that runs in CI but isn't required can still be merged. Run from the scored
repo:

```bash
gh api repos/{owner}/{repo}/rules/branches/<default branch>
gh api repos/{owner}/{repo}/branches/<default branch>/protection
```

The first returns rulesets, so look for `required_status_checks`. The second is
classic protection, which usually needs admin. Together they give the checks that
are **required to merge**.

Compare these with the CI checks that caught planted violations and seeded bugs,
using the workflow files. The planted violations decide the grade. Report any
seeded-bug check that isn't required as evidence.

Work this out in order, and stop at the first that applies:

1. **The host isn't GitHub:** this item is left out, as [grading.md](../grading.md)
   explains.
2. **Every planted-violation catch came from a hook:** the requirement isn't met, even
   if the settings can't be read. Report it as "only hooks caught these", never as
   "unprotected".
3. **Otherwise,** leave hook-only catches out of the comparison, and give each CI
   check that caught a planted violation one of the states below. If any is not
   required, the requirement isn't met. If all are required, it's met. Otherwise this
   item is left out.

- **Required:** either response lists it. A check's name can differ from the job key,
  because of a `name:` override or a matrix suffix. It's also required if a required
  job depends on it through `needs` and fails when it fails, or if it runs inside a
  required external status, such as one `buildkite/pipeline` status covering every
  step.
- **Not required:** both responses can be read, and you can establish that no required
  check covers it.
- **Left out:** you can't establish the mapping, or one response can't be read and
  the other doesn't make it required.

Classic protection can be read if it returns its settings, or a 404 whose message
says the branch isn't protected. Any other 403 or 404 can't be read, and neither can
a failed rules call, so an empty rules response with unreadable classic protection
doesn't prove the branch is unprotected.

Label this static, because it reads settings. It doesn't make Guardrails measured by
itself. Also record whether reviews are required and whether a `CODEOWNERS` file
exists.
