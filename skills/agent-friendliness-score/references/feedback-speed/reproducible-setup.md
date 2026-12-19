# Reproducible setup (Feedback speed)

Check these, each where it applies:

- **Lockfile:** one is committed. A repo without dependencies has no lockfile
  requirement, so this is N/A.
- **Tool versions:** pinned in a file such as `.tool-versions` or
  `rust-toolchain.toml`, or set by a dev container or Nix setup. Documented but
  unpinned doesn't count as pinned.
- **Setup command:** one documented command sets up the project.

During install, note any tool it needed that the repo doesn't pin, and save these for
`result.json`. Any such tool fails the requirement, even one this machine happened to
have. These everyday system tools don't need pinning: `git`, `make`, `curl`, a shell
and its standard utilities, a C compiler and Docker. Anything else does. Tools bundled
with a pinned tool are covered. Label the files static and the install notes measured.

[Dependency updates](../guardrails/dependency-updates.md) starts from these pins and adds GitHub Actions and Docker base
images.
