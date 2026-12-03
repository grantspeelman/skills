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
FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS build
ARG TARGETARCH
SHELL ["/bin/bash", "-o", "pipefail", "-c"]
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl xz-utils \
 && rm -rf /var/lib/apt/lists/*

# The kit's own scripts: git over HTTPS (install hook), dependency install and
# services (startup hook), and the git credential helper.
COPY --chmod=0755 files/ /out/usr/local/libexec/sbx-gps-skills/

# less, with `pager` linked to it: Debian's git (and man) run `pager` when no
# pager is set, and Docker's agent workloads have no `pager` (and not every
# workload has less), so `git branch` failed with "cannot run pager". Debian
# trixie's own package, pinned by version and checked by apt against
# Debian's signed indexes. It links only libc6 and libtinfo6, which the
# workload's bash needs too.
ARG LESS_VERSION=668-1
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends "less=${LESS_VERSION}"; \
    rm -rf /var/lib/apt/lists/*; \
    mkdir -p /out/usr/local/bin; \
    install -m755 /usr/bin/less /out/usr/local/bin/less; \
    ln -s less /out/usr/local/bin/pager; \
    [[ "$(/out/usr/local/bin/less --version)" == "less ${LESS_VERSION%%-*} "* ]]

# ShellCheck: lints the skills' bash scripts (the smoke test runs it). Static
# binary; checksums are the release assets' published SHA-256 digests.
ARG SHELLCHECK_VERSION=0.11.0
ENV SHELLCHECK_SHA256_AMD64=b7af85e41cc99489dcc21d66c6d5f3685138f06d34651e6d34b42ec6d54fe6f6
ENV SHELLCHECK_SHA256_ARM64=68a8133197a50beb8803f8d42f9908d1af1c5540d4bb05fdfca8c1fa47decefc
RUN set -eux; \
    case "${TARGETARCH}" in \
      amd64) ARCH=x86_64;  SHA256="${SHELLCHECK_SHA256_AMD64}" ;; \
      arm64) ARCH=aarch64; SHA256="${SHELLCHECK_SHA256_ARM64}" ;; \
      *) echo "Unsupported arch: ${TARGETARCH}"; exit 1 ;; \
    esac; \
    curl -fsSL --retry 5 --retry-delay 2 --retry-all-errors \
      "https://github.com/koalaman/shellcheck/releases/download/v${SHELLCHECK_VERSION}/shellcheck-v${SHELLCHECK_VERSION}.linux.${ARCH}.tar.gz" \
      -o /tmp/shellcheck.tar.gz; \
    echo "${SHA256}  /tmp/shellcheck.tar.gz" | sha256sum -c -; \
    mkdir -p /out/usr/local/bin; \
    tar -xzf /tmp/shellcheck.tar.gz -C /tmp "shellcheck-v${SHELLCHECK_VERSION}/shellcheck"; \
    install -m755 "/tmp/shellcheck-v${SHELLCHECK_VERSION}/shellcheck" /out/usr/local/bin/shellcheck; \
    /out/usr/local/bin/shellcheck --version | grep -qx "version: ${SHELLCHECK_VERSION}"

# gitleaks: scans commits for secrets before they're pushed. Static binary;
# checksums from the release's gitleaks_<version>_checksums.txt.
ARG GITLEAKS_VERSION=8.30.1
ENV GITLEAKS_SHA256_AMD64=551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb
ENV GITLEAKS_SHA256_ARM64=e4a487ee7ccd7d3a7f7ec08657610aa3606637dab924210b3aee62570fb4b080
RUN set -eux; \
    case "${TARGETARCH}" in \
      amd64) ARCH=x64;   SHA256="${GITLEAKS_SHA256_AMD64}" ;; \
      arm64) ARCH=arm64; SHA256="${GITLEAKS_SHA256_ARM64}" ;; \
      *) echo "Unsupported arch: ${TARGETARCH}"; exit 1 ;; \
    esac; \
    curl -fsSL --retry 5 --retry-delay 2 --retry-all-errors \
      "https://github.com/gitleaks/gitleaks/releases/download/v${GITLEAKS_VERSION}/gitleaks_${GITLEAKS_VERSION}_linux_${ARCH}.tar.gz" \
      -o /tmp/gitleaks.tar.gz; \
    echo "${SHA256}  /tmp/gitleaks.tar.gz" | sha256sum -c -; \
    mkdir -p /out/usr/local/bin; \
    tar -xzf /tmp/gitleaks.tar.gz -C /out/usr/local/bin gitleaks; \
    /out/usr/local/bin/gitleaks version | grep -qx "${GITLEAKS_VERSION}"

# Release tarballs carry the packer's uid; hand the tree to root, as a
# root-run install would have left it.
RUN chown -R 0:0 /out

FROM scratch
COPY --from=build /out/ /
