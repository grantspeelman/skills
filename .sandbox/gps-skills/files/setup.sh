#!/usr/bin/env bash
# Lifecycle startup hook: runs on every sandbox start (create, restart, daemon
# restart, host reboot), as the agent user, alongside the agent, which doesn't
# wait for it. So everything here is idempotent, cheap when nothing changed,
# and safe to run twice at once (the agent or the smoke test may run it too).
#   • Dependencies: installed with the lockfile-respecting command, skipped
#     while the lockfiles hash to what the last good install recorded.
#   • Services: .sandbox/compose.yaml, if the repo has one, started on the
#     sandbox's own Docker Engine. Nothing privileged, no host socket.
# Output goes to /var/log/sbx-kit-startup.log inside the sandbox.
#
# Baked into the kit's image (an edit takes a new sandbox); it reads the
# repo's lockfiles and compose file from the workspace.
set -euo pipefail

log() { echo "sbx-setup: $*"; }

ws="${1:-${WORKSPACE_DIR:-}}"
if [ -z "$ws" ]; then
    log "no workspace (WORKSPACE_DIR unset); nothing to set up"
    exit 0
fi

# WORKSPACE_DIR can be set before the clone is ready, so wait for it.
for _ in $(seq 1 120); do
    git -C "$ws" rev-parse --is-inside-work-tree >/dev/null 2>&1 && break
    sleep 1
done
if ! git -C "$ws" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    log "$ws isn't a git checkout after 120s; skipping setup"
    exit 1
fi
cd "$ws"

state="${XDG_STATE_HOME:-$HOME/.local/state}/sbx-gps-skills"
mkdir -p "$state"
# One run at a time; a second waits for the first.
if command -v flock >/dev/null 2>&1; then
    exec 9>"$state/lock"
    flock 9
else
    log "flock not found; not locking against a concurrent run"
fi

status=0

# ---- Dependencies --------------------------------------------------------
# With deps_lockfiles set, define two functions as well:
#   deps_lockfiles  files whose content decides whether to reinstall
#   deps_ready      true when the install output is present, so a deleted
#                   node_modules or .venv is reinstalled even if the hash matches
#   deps_install    the lockfile-respecting install command
deps_lockfiles=()

# This repo has no dependencies to install.

missing=()
for f in "${deps_lockfiles[@]}"; do [ -f "$f" ] || missing+=("$f"); done
if [ ${#missing[@]} -gt 0 ]; then
    log "lockfile missing: ${missing[*]}; dependencies not installed"
    status=1
elif [ ${#deps_lockfiles[@]} -gt 0 ]; then
    hash="$(sha256sum "${deps_lockfiles[@]}" | sha256sum | cut -d' ' -f1)"
    stamp="$state/deps.sha256"
    if [ "$(cat "$stamp" 2>/dev/null || true)" = "$hash" ] && deps_ready; then
        log "dependencies up to date"
    # 9>&-: children the install leaves running mustn't hold the lock.
    elif deps_install 9>&-; then
        printf '%s\n' "$hash" > "$stamp.tmp" && mv "$stamp.tmp" "$stamp"
        log "dependencies installed"
    else
        rm -f "$stamp"
        log "dependency install failed"
        status=1
    fi
fi

# ---- Services ------------------------------------------------------------
compose=.sandbox/compose.yaml
if [ -f "$compose" ]; then
    # The sandbox's Docker Engine may still be starting.
    for _ in $(seq 1 60); do
        docker info >/dev/null 2>&1 && break
        sleep 1
    done
    if ! docker info >/dev/null 2>&1; then
        log "Docker Engine isn't answering; services not started"
        status=1
    elif docker compose -f "$compose" -p sbx-gps-skills up -d --wait 9>&-; then
        log "services up"
    else
        log "services failed to start: docker compose -f $compose -p sbx-gps-skills logs"
        status=1
    fi
fi

exit "$status"
