#!/bin/bash
# Claude Code SessionStart hook: installs the tools this repo's checks need
# (see .github/workflows/sbx-ci.yml and .github/workflows/skills.yml), so
# claude.ai cloud sessions can run
#   bash -n + shellcheck --severity=warning on .sandbox/ and scripts/, and
#   gitleaks git --redact --no-banner --verbose .
# Docker builds and the smoke test need Docker and are out of scope.
# Idempotent: each tool is skipped once the pinned version is on PATH.
# Progress goes to stderr so stdout (hook context) stays empty.
set -euo pipefail

# Local sessions have their own toolchain; only set up cloud ones.
if [ "${CLAUDE_CODE_REMOTE:-}" != "true" ]; then exit 0; fi

exec 1>&2

# Same pins and checksums as .sandbox/gps-skills/gps-skills.dockerfile, so the
# cloud session lints and scans like the kit and CI.
SHELLCHECK_VERSION=0.11.0
SHELLCHECK_SHA256_AMD64=b7af85e41cc99489dcc21d66c6d5f3685138f06d34651e6d34b42ec6d54fe6f6
SHELLCHECK_SHA256_ARM64=68a8133197a50beb8803f8d42f9908d1af1c5540d4bb05fdfca8c1fa47decefc
GITLEAKS_VERSION=8.30.1
GITLEAKS_SHA256_AMD64=551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb
GITLEAKS_SHA256_ARM64=e4a487ee7ccd7d3a7f7ec08657610aa3606637dab924210b3aee62570fb4b080

log() { echo "session-start: $*"; }

case "$(uname -m)" in
    x86_64 | amd64)
        SC_ARCH=x86_64; SC_SHA256="$SHELLCHECK_SHA256_AMD64"
        GL_ARCH=x64; GL_SHA256="$GITLEAKS_SHA256_AMD64" ;;
    aarch64 | arm64)
        SC_ARCH=aarch64; SC_SHA256="$SHELLCHECK_SHA256_ARM64"
        GL_ARCH=arm64; GL_SHA256="$GITLEAKS_SHA256_ARM64" ;;
    *) log "unsupported arch $(uname -m); skipping tool install"; exit 0 ;;
esac

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# Retries ride out flaky proxy connections; TLS is verified as usual.
fetch() { curl -fsSL --retry 5 --retry-delay 2 --retry-all-errors -o "$2" "$1"; }

# apt's shellcheck is older than the kit's; use the pinned static binary.
if shellcheck --version 2>/dev/null | grep -qx "version: ${SHELLCHECK_VERSION}"; then
    log "shellcheck ${SHELLCHECK_VERSION} already installed"
else
    log "installing shellcheck ${SHELLCHECK_VERSION}"
    fetch "https://github.com/koalaman/shellcheck/releases/download/v${SHELLCHECK_VERSION}/shellcheck-v${SHELLCHECK_VERSION}.linux.${SC_ARCH}.tar.gz" \
        "$tmp/shellcheck.tar.gz"
    echo "${SC_SHA256}  $tmp/shellcheck.tar.gz" | sha256sum -c -
    tar -xzf "$tmp/shellcheck.tar.gz" -C "$tmp" "shellcheck-v${SHELLCHECK_VERSION}/shellcheck"
    install -m755 "$tmp/shellcheck-v${SHELLCHECK_VERSION}/shellcheck" /usr/local/bin/shellcheck
    hash -r
    shellcheck --version | grep -qx "version: ${SHELLCHECK_VERSION}"
fi

# gitleaks: the CI secret scan over the full history.
if gitleaks version 2>/dev/null | grep -qx "${GITLEAKS_VERSION}"; then
    log "gitleaks ${GITLEAKS_VERSION} already installed"
else
    log "installing gitleaks ${GITLEAKS_VERSION}"
    fetch "https://github.com/gitleaks/gitleaks/releases/download/v${GITLEAKS_VERSION}/gitleaks_${GITLEAKS_VERSION}_linux_${GL_ARCH}.tar.gz" \
        "$tmp/gitleaks.tar.gz"
    echo "${GL_SHA256}  $tmp/gitleaks.tar.gz" | sha256sum -c -
    tar -xzf "$tmp/gitleaks.tar.gz" -C "$tmp" gitleaks
    install -m755 "$tmp/gitleaks" /usr/local/bin/gitleaks
    hash -r
    gitleaks version | grep -qx "${GITLEAKS_VERSION}"
fi
