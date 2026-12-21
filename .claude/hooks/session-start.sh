#!/bin/bash
# Claude Code SessionStart hook: installs the tools this repo's checks need
# (see .github/workflows/sbx-ci.yml and .github/workflows/skills.yml), so
# claude.ai cloud sessions can run
#   scripts/lint.sh (ShellCheck, shfmt, rumdl, yamlfmt, ryl, actionlint and
#   hadolint on the repo's files), and
#   gitleaks git --redact --no-banner --verbose .
# The tools and their checksums are pinned in mise.toml and mise.lock;
# this installs the pinned mise (https://mise.jdx.dev) into /usr/local/bin,
# runs `mise install` from the project, and puts mise's shims first on PATH
# for the session's commands, through $CLAUDE_ENV_FILE. A shim runs the
# version the config in the current directory pins.
# Docker builds and the smoke test need Docker and are out of scope.
# Idempotent: mise is downloaded only when the pinned version is missing, and
# `mise install` skips tools already installed. Progress goes to stderr so
# stdout (hook context) stays empty.
set -euo pipefail

# Local sessions have their own toolchain; only set up cloud ones.
if [ "${CLAUDE_CODE_REMOTE:-}" != "true" ]; then exit 0; fi

exec 1>&2

# mise itself: the same pin as .sandbox/gps-skills/gps-skills.dockerfile
# (and the setup-sbx template's copy). The static (musl) Linux binaries;
# checksums from the release's SHASUMS256.txt.
MISE_VERSION=2026.12.5
MISE_SHA256_LINUX_X64=a3c6367e05302bb28650da1937ea0c1f3aeef252a74bb1df84cb1c2bb670e1d8
MISE_SHA256_LINUX_ARM64=9a3e30e5dbfe6a46fbba02e87d01a80b0ad0d078dfab5d35ced41373d0ca9388

log() { echo "session-start: $*"; }

case "$(uname -m)" in
    x86_64 | amd64)
        ARCH=x64
        SHA256="$MISE_SHA256_LINUX_X64"
        ;;
    aarch64 | arm64)
        ARCH=arm64
        SHA256="$MISE_SHA256_LINUX_ARM64"
        ;;
    *)
        log "unsupported arch $(uname -m); skipping tool install"
        exit 0
        ;;
esac

mise=/usr/local/bin/mise
# `mise --version` prints "<version> <platform> (<date>)".
installed() { [ "$("$mise" --version 2>/dev/null | cut -d' ' -f1)" = "$MISE_VERSION" ]; }
if installed; then
    log "mise ${MISE_VERSION} already installed"
else
    log "installing mise ${MISE_VERSION}"
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT
    # Retries ride out flaky proxy connections; TLS is verified as usual.
    curl -fsSL --retry 5 --retry-delay 2 --retry-all-errors -o "$tmp/mise" \
        "https://github.com/jdx/mise/releases/download/v${MISE_VERSION}/mise-v${MISE_VERSION}-linux-${ARCH}-musl"
    echo "${SHA256}  $tmp/mise" | sha256sum -c -
    install -m755 "$tmp/mise" "$mise"
    installed
fi

cd "${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel)}"
# The checkout is the repo's own; trusting it lets mise read its settings.
"$mise" trust --quiet
# mise retries each download itself; this also rides out a longer outage.
# The pinned mise's dir first on PATH, so the shims it writes call it and
# not another mise the image may have.
export PATH="${mise%/*}:$PATH"
for attempt in 1 2 3; do
    if "$mise" install; then break; fi
    if [ "$attempt" -ge 3 ]; then
        log "mise install failed"
        exit 1
    fi
    log "mise install failed; retrying"
    sleep 5
done

shims="${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}/shims"
if [ ! -d "$shims" ]; then
    log "no mise shims at $shims"
    exit 1
fi
for tool in shellcheck shfmt rumdl yamlfmt ryl actionlint hadolint gitleaks; do
    if ! PATH="$shims:$PATH" "$tool" --version >/dev/null 2>&1; then
        log "$tool doesn't run"
        exit 1
    fi
done

# Claude Code sources this file before each Bash command.
if [ -z "${CLAUDE_ENV_FILE:-}" ]; then
    log "CLAUDE_ENV_FILE unset; add $shims to PATH yourself"
else
    line="export PATH=\"$shims:\$PATH\""
    grep -qxF "$line" "$CLAUDE_ENV_FILE" 2>/dev/null || printf '%s\n' "$line" >>"$CLAUDE_ENV_FILE"
fi
log "linters and gitleaks ready (mise shims first on PATH)"
