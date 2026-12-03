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
# services (startup hook), the git credential helper, and `pager`.
COPY --chmod=0755 files/ /out/usr/local/libexec/sbx-__PROJECT__/

# `pager` on PATH (the script is in files/): Debian's git runs `pager` when
# no pager is set, and Docker's agent workloads have none, so `git branch`
# failed with "cannot run pager".
RUN mkdir -p /out/usr/local/bin \
 && ln -s /usr/local/libexec/sbx-__PROJECT__/pager /out/usr/local/bin/pager

# __PROJECT_TOOLCHAIN__

# Release tarballs carry the packer's uid; hand the tree to root, as a
# root-run install would have left it.
RUN chown -R 0:0 /out

FROM scratch
COPY --from=build /out/ /
