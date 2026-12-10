#!/usr/bin/env bash
# Lifecycle startup hook: runs on every sandbox start (create, restart, daemon
# restart, host reboot), as the agent user, alongside the agent, which doesn't
# wait for it. So everything here is idempotent, cheap when nothing changed,
# and safe to run twice at once (the agent or the smoke test may run it too).
#   • Tools: if the repo has a mise config, `mise install` (mise comes with
#     the kit), checked against the repo's mise.lock, and each of mise's
#     shims linked into ~/.local/bin so the agent finds the tools on PATH.
#   • Dependencies: installed with the lockfile-respecting command, skipped
#     while the lockfiles hash to what the last good install recorded.
#   • Services: .sandbox/compose.yaml, if the repo has one, started on the
#     sandbox's own Docker Engine. Nothing privileged, no host socket.
# Output goes to /var/log/sbx-kit-startup.log inside the sandbox.
#
# Baked into the kit's image (an edit takes a new sandbox); it reads the
# repo's mise config, lockfiles and compose file from the workspace.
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

# ---- Tools ---------------------------------------------------------------
# The repo's tools, from its mise config. A mixin can't change the
# workload's PATH, but Docker's agent workloads put ~/.local/bin first on it
# (checked 2026-12-08 for sbx/shell, sbx/claude and sbx/codex), so each of
# mise's shims is linked there. A shim runs the version the config in the
# current directory pins. With the repo's mise.lock, mise verifies each
# download against the checksum recorded there.
has_mise_config=no
for f in mise.toml .mise.toml .config/mise.toml mise/config.toml .mise/config.toml \
        .config/mise/config.toml .tool-versions; do
    [ -f "$f" ] && has_mise_config=yes
done
if [ "$has_mise_config" = yes ]; then
    shims="${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}/shims"
    bin="$HOME/.local/bin"
    if ! command -v mise >/dev/null 2>&1; then
        log "mise not found (the kit's dockerfile installs it); tools not installed"
        status=1
    # The workspace is this sandbox's own clone; trust lets mise apply its
    # settings. 9>&-: nothing mise starts may hold the lock.
    elif mise trust --quiet && mise install 9>&-; then
        mkdir -p "$bin"
        for s in "$shims"/*; do
            [ -e "$s" ] || continue
            t="$bin/${s##*/}"
            [ "$(readlink "$t" 2>/dev/null || true)" = "$s" ] && continue
            # Never replace something else there, such as the agent itself.
            if [ -e "$t" ] || [ -L "$t" ]; then
                log "not linking ${s##*/}: $t already exists"
                continue
            fi
            ln -s "$s" "$t"
        done
        # Drop links to shims of tools the config no longer has.
        for t in "$bin"/*; do
            if [ -L "$t" ] && [ ! -e "$t" ]; then
                case "$(readlink "$t")" in "$shims"/*) rm -f "$t" ;; esac
            fi
        done
        log "tools installed"
    else
        log "tool install failed (mise install)"
        status=1
    fi
fi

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
