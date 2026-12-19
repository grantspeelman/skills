# Security settings (Guardrails, optional)

Push protection, Dependabot alerts, CodeQL default setup and dismissed alerts are
GitHub settings, not files. Run from the scored repo:

```bash
gh api repos/{owner}/{repo} --jq '.permissions.admin, .security_and_analysis'
gh api repos/{owner}/{repo}/vulnerability-alerts
gh api repos/{owner}/{repo}/code-scanning/default-setup
gh api --paginate \
  "repos/{owner}/{repo}/code-scanning/alerts?state=dismissed&per_page=100" \
  --jq '.[].most_recent_instance.location.path'
```

The first shows whether you're an admin, and whether push protection is `enabled`.
Without admin, `security_and_analysis` is `null`, which can't be read. The second
returns 204 when Dependabot alerts are on, and 404 when they're off for an admin; a
404 without admin can't be read. The third shows whether CodeQL default setup is
`configured`, as evidence only. Results that only go to GitHub code scanning count
when the rules response from merge rules has a `code_scanning` rule, as
[scoring.md](scoring.md) says. The fourth prints each dismissed alert's path. Count
those in production paths as security suppressions, and test ones separately. For
the last two, a 403 or 404 can't be read. [scoring.md](scoring.md) says what's left
out when a setting can't be read. Label these static.
