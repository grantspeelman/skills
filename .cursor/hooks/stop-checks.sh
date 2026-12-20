#!/bin/bash
# Grok Build Cloud Agent Stop hook: runs the same scoped checks as Claude's
# .claude/hooks/stop-checks.sh. Grok sends JSON on stdin (status, loop_count)
# and expects JSON on stdout. Claude's hook reads a Claude payload, exits 0
# at once when stop_hook_active is true, and on failure exits 2 with a
# report on stderr.
#
# Only a completed turn is checked. Any other status, or invalid JSON,
# returns {}. Every completed turn runs the checker with
# stop_hook_active false, including follow-up turns (loop_count > 0).
# Grok's loop_limit (default 5) is the loop guard. On checker success this
# prints {}. On checker failure it prints {"followup_message": "..."} with
# the checker report as the body. If the project dir or the checker cannot
# be resolved, it prints a followup_message explaining that. Diagnostics go
# to stderr; stdout is JSON only. The checker itself is unchanged.
set -euo pipefail

payload="$(cat)"

parsed="$(printf '%s' "$payload" | python3 -c '
import json, sys
try:
    data = json.load(sys.stdin)
except json.JSONDecodeError:
    print("invalid")
    raise SystemExit(0)
if not isinstance(data, dict):
    print("invalid")
    raise SystemExit(0)
status = data.get("status")
if not isinstance(status, str):
    status = ""
print(status)
')"

if [ "$parsed" = "invalid" ]; then
    printf '%s\n' '{}'
    exit 0
fi

status="$parsed"

if [ "$status" != "completed" ]; then
    printf '%s\n' '{}'
    exit 0
fi

# JSON followup_message plus the same note on stderr. Used when the checker
# cannot be found, so the failure is not hidden as success.
followup() {
    local msg="$1"
    printf '%s\n' "$msg" >&2
    python3 -c 'import json, sys; print(json.dumps({"followup_message": sys.argv[1]}))' "$msg"
    exit 0
}

# Prefer the Cloud Agent project dir, then git toplevel. Do not fall back
# to pwd: a drifted cwd may not contain the checker.
if [ -n "${CURSOR_PROJECT_DIR:-}" ]; then
    repo="$CURSOR_PROJECT_DIR"
elif repo="$(git rev-parse --show-toplevel 2>/dev/null)" && [ -n "$repo" ]; then
    :
else
    followup "stop-checks: cannot resolve the project directory"
fi
export CLAUDE_PROJECT_DIR="$repo"

checker="$repo/.claude/hooks/stop-checks.sh"
if [ ! -f "$checker" ]; then
    followup "stop-checks: missing ${checker}"
fi

# Always run the checker on a completed turn. Follow-up turns are rechecked;
# Grok's loop_limit stops the loop.
claude_payload='{"stop_hook_active": false}'

set +e
report="$(printf '%s' "$claude_payload" | "$checker" 2>&1)"
rc=$?
set -e

if [ "$rc" -eq 0 ]; then
    printf '%s\n' '{}'
    exit 0
fi

# Checker failure (typically exit 2): use the report as the follow-up body.
# Claude's checker already tells the agent to fix the files or say why not.
if [ -n "$report" ]; then
    printf '%s\n' "$report" >&2
fi
python3 -c '
import json, sys
report = sys.stdin.read()
message = report if report.strip() else "Stop checks failed on the changed files."
print(json.dumps({"followup_message": message}))
' <<<"$report"
exit 0
