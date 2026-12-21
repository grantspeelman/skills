#!/bin/bash
# Grok Build Cloud Agent install: trusts this checkout, installs the tools
# mise.toml pins (the linters scripts/lint.sh runs, and gitleaks) from
# mise.lock, and links the real binaries into /usr/local/bin so they work
# from any directory.
#
# Saved Builds check the repo out at /agent/repos/skills. This Cloud Agent
# uses /workspace. ~/.local/bin is not on PATH here, so the binaries are
# linked into /usr/local/bin instead. /usr/local/bin/mise is left alone.
# Idempotent: mise install skips tools already present, and a link already
# pointing at the same target is left as is. Fail if the repo cannot be
# resolved or if install fails.
set -euo pipefail

log() { echo "install-tools: $*" >&2; }

# True when $1 looks like this repo's checkout.
is_repo() {
    local d="$1"
    [ -n "$d" ] && [ -d "$d" ] && [ -f "$d/.cursor/install-tools.sh" ] && [ -f "$d/mise.toml" ]
}

# Saved Builds use /agent/repos/skills; this VM uses /workspace. Then the
# current directory, then git toplevel only when that command succeeds.
repo=
for d in /agent/repos/skills /workspace "$(pwd)"; do
    if is_repo "$d"; then
        repo="$d"
        break
    fi
done
if [ -z "$repo" ]; then
    toplevel="$(git rev-parse --show-toplevel 2>/dev/null || true)"
    if [ -n "$toplevel" ] && is_repo "$toplevel"; then
        repo="$toplevel"
    fi
fi
if [ -z "$repo" ]; then
    log "could not find the gps-skills checkout (tried /agent/repos/skills, /workspace, $(pwd), git toplevel)"
    exit 1
fi
cd "$repo"

mise=/usr/local/bin/mise
if [ ! -x "$mise" ]; then
    log "mise not found at ${mise}; run .cursor/install-mise.sh first"
    exit 1
fi

as_root() {
    if [ "$(id -u)" -eq 0 ]; then
        "$@"
    else
        sudo "$@"
    fi
}

# The checkout is the repo's own; trusting it lets mise read its settings.
"$mise" trust --quiet
# The pinned mise's dir first on PATH, so `mise which` uses it and not
# another mise the image may have.
export PATH="${mise%/*}:$PATH"
# mise retries each download itself; this also rides out a longer outage.
for attempt in 1 2 3; do
    if "$mise" install; then break; fi
    [ "$attempt" -lt 3 ] || {
        log "mise install failed"; exit 1
    }
    log "mise install failed; retrying"
    sleep 5
done

# Link the real binaries, not mise shims: a shim looks up the tool version
# from the current directory and fails outside the trusted checkout.
# Never replace /usr/local/bin/mise.
link_tool() {
    local name="$1"
    local src dest
    src="$("$mise" which "$name")"
    if [ -z "$src" ] || [ ! -x "$src" ]; then
        log "mise which ${name} did not return an executable"
        exit 1
    fi
    dest="/usr/local/bin/$name"
    if [ "$(readlink "$dest" 2>/dev/null || true)" = "$src" ]; then
        return 0
    fi
    as_root ln -sfn "$src" "$dest"
}

# The same tools Claude's SessionStart hook verifies after `mise install`.
tools=(shellcheck shfmt rumdl yamlfmt ryl actionlint hadolint gitleaks)
for name in "${tools[@]}"; do
    link_tool "$name"
done
for name in "${tools[@]}"; do
    if ! PATH="/usr/local/bin:$PATH" "$name" --version >/dev/null; then
        log "${name} doesn't run"
        exit 1
    fi
done
log "linters and gitleaks ready on PATH"
