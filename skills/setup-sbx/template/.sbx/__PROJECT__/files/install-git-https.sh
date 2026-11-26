#!/bin/sh
# Lifecycle install hook: runs once, as root, when the sandbox is created.
# Points git at GitHub over HTTPS with a credential helper that hands it the
# proxy-managed placeholder; the host proxy replaces the Authorization header
# with the real token stored by `sbx secret set github`. SSH remotes (copied
# from the host checkout in clone mode) are rewritten to HTTPS, since there is
# no SSH agent and github.com:22 isn't allowlisted. Safe to re-run.
set -eu

helper=/usr/local/libexec/sbx-__PROJECT__/git-credential-github

git config --system --unset-all url.https://github.com/.insteadof 2>/dev/null || true
git config --system --add url.https://github.com/.insteadOf git@github.com:
git config --system --add url.https://github.com/.insteadOf ssh://git@github.com/

# The empty helper resets any helper the workload set for github.com.
git config --system --unset-all credential.https://github.com.helper 2>/dev/null || true
git config --system --add credential.https://github.com.helper ''
git config --system --add credential.https://github.com.helper "$helper"

# `git push` of a new branch works without -u.
git config --system push.default current
