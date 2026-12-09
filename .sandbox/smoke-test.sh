#!/usr/bin/env bash
# Checks that the sandbox environment is fit for gps-skills. Run it from the
# workspace root, inside the sandbox:
#   sbx exec <sandbox> bash -c 'cd "$WORKSPACE_DIR" && .sandbox/smoke-test.sh'
# CI (.github/workflows/sbx-ci.yml) runs it in plain Docker, on Docker's shell
# workload with this kit's overlay copied on top, so the checks that need a
# real sandbox (network policy, SSH agent, services) only run where
# IS_SANDBOX=1.
set -euo pipefail

fail() { echo "FAIL: $*" >&2; exit 1; }
pass() { echo "ok - $*"; }
skip() { echo "skip - $*"; }
in_sandbox() { [ "${IS_SANDBOX:-}" = 1 ]; }

lib=/usr/local/libexec/sbx-gps-skills
[ -x "$lib/setup.sh" ] || fail "the kit's overlay isn't installed ($lib/setup.sh missing)"
pass "kit overlay installed"

echo "# git over HTTPS"
[ "$(git ls-remote --get-url git@github.com:octo/repo.git)" = https://github.com/octo/repo.git ] \
    || fail "git doesn't rewrite GitHub SSH remotes to HTTPS"
pass "GitHub SSH remotes go over HTTPS"
printf 'protocol=https\nhost=github.com\n\n' | GIT_TERMINAL_PROMPT=0 git credential fill 2>/dev/null \
    | grep -qx 'username=x-access-token' || fail "git has no credential helper for github.com"
pass "git has the proxy-managed credential helper for github.com"
if [ -n "$(git config user.name || true)" ] && [ -n "$(git config user.email || true)" ]; then
    pass "git identity set ($(git config user.name))"
elif in_sandbox; then
    fail "no git user.name/user.email (commits would be agent@...docker.internal). Set your host's git identity and recreate, or from the host: sbx exec <sandbox> git config --global user.name 'Your Name'; sbx exec <sandbox> git config --global user.email you@example.com"
else
    skip "git identity (not set here; sbx supplies it inside a sandbox)"
fi

echo "# pager"
[ "$(command -v pager)" = /usr/local/bin/pager ] || fail "the kit's pager isn't first on PATH ($(command -v pager || echo none))"
[ "$(printf 'x\n' | pager)" = x ] || fail "pager doesn't run"
pass "pager runs"
git_pager="$(git var GIT_PAGER)" || fail "git var GIT_PAGER failed"
# git runs its pager through the shell.
[ "$(printf 'x\n' | sh -c "$git_pager")" = x ] || fail "git's pager ($git_pager) doesn't run; check GIT_PAGER, PAGER and core.pager"
pass "git's pager ($git_pager) runs"

echo "# dependency setup"
"$lib/setup.sh" "$PWD" || fail "setup.sh failed"
pass "setup.sh ran"
"$lib/setup.sh" "$PWD" > /tmp/sbx-setup-again.log 2>&1 || { cat /tmp/sbx-setup-again.log >&2; fail "setup.sh failed on a second run"; }
if grep -q 'dependencies installed' /tmp/sbx-setup-again.log; then
    cat /tmp/sbx-setup-again.log >&2; fail "setup.sh reinstalled dependencies with nothing changed"
fi
pass "setup.sh is idempotent"

echo "# project"
shellcheck --version | grep -qx 'version: 0.11.0' || fail "shellcheck isn't the pinned 0.11.0"
pass "shellcheck 0.11.0"
[ "$(gitleaks version)" = 8.30.1 ] || fail "gitleaks isn't the pinned 8.30.1"
pass "gitleaks 8.30.1"
mapfile -t scripts < <(git ls-files '*.sh' .sandbox/gps-skills/files/)
# Warnings and errors; info-level notes don't fail the check.
shellcheck --severity=warning "${scripts[@]}" || fail "shellcheck found problems"
pass "shellcheck passes on ${#scripts[@]} scripts"
scripts/test-check-skill-refs.sh > /tmp/skill-refs-tests.log 2>&1 || { cat /tmp/skill-refs-tests.log >&2; fail "check-skill-refs tests failed"; }
pass "check-skill-refs tests pass"
scripts/check-skill-refs.sh > /tmp/skill-refs.log 2>&1 || { cat /tmp/skill-refs.log >&2; fail "a skill refers to something outside its folder, which doesn't ship"; }
pass "skills only refer inside their own folders"

echo "# sandbox boundary"
if in_sandbox; then
    [ -z "${SSH_AUTH_SOCK:-}" ] || fail "an SSH agent is forwarded (SSH_AUTH_SOCK=$SSH_AUTH_SOCK)"
    pass "no SSH agent"
    # The proxy answers a blocked host with HTTP 403, which curl -f treats as
    # a failure, so a 403 and a refused connection both count as blocked.
    if curl -fsS --max-time 15 -o /dev/null https://example.com/ 2>/dev/null; then
        fail "example.com is reachable: is the host-wide policy deny-all? (sbx policy ls)"
    fi
    pass "a host outside the allowlist is blocked"
    if [ -f .sandbox/compose.yaml ]; then
        running="$(docker compose -f .sandbox/compose.yaml -p sbx-gps-skills ps --status running --quiet)"
        [ -n "$running" ] || fail "no services running"
        pass "services running"
    fi
else
    skip "SSH agent, network policy and services (not in a sandbox)"
fi

echo "all smoke tests passed"
