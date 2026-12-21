# syntax=docker/dockerfile:1
# The kit's content: an overlay that sbx adds on top of the agent workload's
# filesystem. Everything goes under /out in the build stage and is copied onto
# scratch, so the overlay carries only what this repo adds, not the builder's
# Debian. The build runs on the builder's network, outside the sandbox policy.
#
# Rules for additions (see the setup-sbx skill):
#   • Pin every download: ARG <TOOL>_VERSION plus a SHA-256 for each
#     architecture, checked with sha256sum -c. Take checksums from the
#     project's published checksum file or by downloading and hashing both
#     architectures. Never write a checksum you didn't get that way.
#   • Prefer static binaries. Anything dynamic links against the workload's
#     libraries (Debian 13 on Docker's agent images), so check it runs there.
#   • Install under /out/opt/<tool> or /out/usr/local, with symlinks in
#     /out/usr/local/bin: a mixin can't change the workload's PATH.
#   • One "why" comment per addition.
#   • Tools the repo's mise config (mise.toml and mise.lock) can pin go
#     there, not here: files/setup.sh installs them with the mise below on
#     every start, so the sandbox, CI and (where there is one) the
#     SessionStart hook share one set of pins.
FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS build
ARG TARGETARCH
SHELL ["/bin/bash", "-o", "pipefail", "-c"]
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl xz-utils \
 && rm -rf /var/lib/apt/lists/*

# The kit's own scripts: git over HTTPS (install hook), dependency install and
# services (startup hook), the git credential helper, and `pager`.
COPY --chmod=0755 files/ /out/usr/local/libexec/sbx-gps-skills/

# `pager` on PATH (the script is in files/): Debian's git runs `pager` when
# no pager is set, and Docker's agent workloads have none, so `git branch`
# failed with "cannot run pager".
RUN mkdir -p /out/usr/local/bin \
 && ln -s /usr/local/libexec/sbx-gps-skills/pager /out/usr/local/bin/pager

# mise (https://mise.jdx.dev): files/setup.sh runs `mise install` on every
# start, for the tools the repo's mise config pins, verified against its
# mise.lock. The kit is built without the repo, so it carries only mise.
# Static (musl) binary; checksums from the release's SHASUMS256.txt. The same
# pin as CI's jdx/mise-action step (.github/workflows/sbx-ci.yml) and, where
# there is one, .claude/hooks/session-start.sh.
ARG MISE_VERSION=2026.12.5
ENV MISE_SHA256_AMD64=a3c6367e05302bb28650da1937ea0c1f3aeef252a74bb1df84cb1c2bb670e1d8
ENV MISE_SHA256_ARM64=9a3e30e5dbfe6a46fbba02e87d01a80b0ad0d078dfab5d35ced41373d0ca9388
RUN set -eux; \
    case "${TARGETARCH}" in \
      amd64) ARCH=x64;   SHA256="${MISE_SHA256_AMD64}" ;; \
      arm64) ARCH=arm64; SHA256="${MISE_SHA256_ARM64}" ;; \
      *) echo "Unsupported arch: ${TARGETARCH}"; exit 1 ;; \
    esac; \
    curl -fsSL --retry 5 --retry-delay 2 --retry-all-errors \
      "https://github.com/jdx/mise/releases/download/v${MISE_VERSION}/mise-v${MISE_VERSION}-linux-${ARCH}-musl" \
      -o /tmp/mise; \
    echo "${SHA256}  /tmp/mise" | sha256sum -c -; \
    install -D -m755 /tmp/mise /out/usr/local/bin/mise; \
    test "$(/out/usr/local/bin/mise --version | cut -d' ' -f1)" = "${MISE_VERSION}"

# This repo's tools (its linters and gitleaks) are pinned in ../../mise.toml.

# Hand the tree to root (release tarballs carry the packer's uid), as a
# root-run install would leave it.
RUN chown -R 0:0 /out

FROM scratch
COPY --from=build /out/ /
