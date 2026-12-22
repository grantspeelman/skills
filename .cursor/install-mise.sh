#!/bin/bash
# Grok Build Cloud Agent baseInstall: installs the same pinned mise that
# .claude/hooks/session-start.sh puts on claude.ai cloud sessions. The
# tools themselves (the linters and gitleaks) come from the repo's mise.toml
# in install-tools.sh, after the checkout is trusted.
#
# The static (musl) Linux binaries; checksums from the release's
# SHASUMS256.txt. Same pin as session-start.sh. Idempotent: the download
# runs only when /usr/local/bin/mise is missing or not this version.
# Progress goes to stderr. Docker is out of scope, as on Claude cloud.
set -euo pipefail

# A global tool install; the caller may have started in /agent or a repo.
cd /tmp

# mise itself: the same pin as .claude/hooks/session-start.sh,
# .sandbox/gps-skills/gps-skills.dockerfile and its template copy.
MISE_VERSION=2026.12.5
MISE_SHA256_LINUX_X64=a3c6367e05302bb28650da1937ea0c1f3aeef252a74bb1df84cb1c2bb670e1d8
MISE_SHA256_LINUX_ARM64=9a3e30e5dbfe6a46fbba02e87d01a80b0ad0d078dfab5d35ced41373d0ca9388

log() { echo "install-mise: $*" >&2; }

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
        log "unsupported arch $(uname -m)"; exit 1
        ;;
esac

mise=/usr/local/bin/mise
# `mise --version` prints "<version> <platform> (<date>)".
installed() { [ "$("$mise" --version 2>/dev/null | cut -d' ' -f1)" = "$MISE_VERSION" ]; }

# /usr/local/bin is root-owned on this image; passwordless sudo is available.
as_root() {
    if [ "$(id -u)" -eq 0 ]; then
        "$@"
    else
        sudo "$@"
    fi
}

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
    as_root install -m755 "$tmp/mise" "$mise"
    installed
fi

log "mise ${MISE_VERSION} ready at ${mise}"
