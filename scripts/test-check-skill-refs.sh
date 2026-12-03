#!/usr/bin/env bash
# Tests scripts/check-skill-refs.sh against throwaway fixture repos. Each case
# builds a skills/<name>/ layout in a temp dir, runs the checker on it, and
# checks the exit code and that exactly the expected path:line problems show.
# Usage: scripts/test-check-skill-refs.sh
set -euo pipefail

checker="$(cd "$(dirname "$0")" && pwd)/check-skill-refs.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
failures=0
repo=""

# Starts a new fixture repo.
fixture() { repo="$tmp/$1"; mkdir -p "$repo/skills"; touch "$repo/skills/.gitkeep"; }
# Writes stdin to a file in the current fixture.
put() { mkdir -p "$(dirname "$repo/$1")"; cat > "$repo/$1"; }

# Prints the result of case $1: passed if $2 is 1, else failed, with output $3.
report() {
    if [ "$2" = 1 ]; then
        echo "ok - $1"
    else
        echo "FAIL - $1"; sed 's/^/    | /' <<< "$3"; failures=$((failures + 1))
    fi
}

# Runs the checker on the current fixture. Expects exit code $1 and exactly
# the problems given as the remaining args, each a path:line prefix.
expect() {
    local name=$1 want=$2 got=0 output ok=1 loc
    shift 2
    output="$(GITHUB_ACTIONS='' "$checker" "$repo" 2>&1)" || got=$?
    [ "$got" = "$want" ] || { echo "  exit code $got, wanted $want"; ok=0; }
    for loc in "$@"; do
        grep -qF -- "$loc: " <<< "$output" || { echo "  missing problem at $loc"; ok=0; }
    done
    if [ "$(grep -c '^skills/.*:[0-9]*: ' <<< "$output" || true)" != $# ]; then
        echo "  wanted $# problem(s)"; ok=0
    fi
    report "$name" "$ok" "$output"
}

# --- Allowed: none of these is a problem.
fixture clean
put skills/a/SKILL.md <<'EOF'
---
name: a
description: A [link](references/b.md) in the frontmatter.
---
# Skill A

See [b](references/b.md), [b's part](references/b.md#part-two), ![img](img.png),
[same file](#usage), [dup](#usage-1), [explicit](#here), [here](./) and [ref].

[ref]: references/b.md "Title"

## Usage
## Usage
<a name="here"></a>

Links: <https://example.com>, [web](https://example.com/x.md), [mail](mailto:x@example.com).
Placeholders: [p](<your-file>.md), [q](__PROJECT__/x), [r]({path}), [s]($DIR/x), [t](*.md).
Inline code isn't a link: `[x](../../README.md)`, and `AGENTS.md` or `.claude/settings.json` describe the user's repo.
<img src="img.png" alt=""> <a href="references/b.md#part-two">b</a>
[skipped](../../README.md) <!-- skill-refs: ignore -->

```md
[in a fence](../../README.md) and `skills/other/SKILL.md` and the gps-skills README
```

~~~
[tilde fence](missing.md)
~~~
EOF
put skills/a/references/b.md <<'EOF'
Back to [SKILL.md](../SKILL.md#skill-a).

## Part `two`!

```
# not a heading
```
EOF
touch "$repo/skills/a/img.png"
put skills/a/scripts/run.sh <<'EOF'
echo "see the gps-skills README" # skill-refs: ignore
EOF
put skills/t/template/.sandbox/README.md <<'EOF'
# Kit for __PROJECT__
See [the CI](../.github/workflows/ci.yml), [ports](#ports) and [the kit](__PROJECT__/x.yaml).
## Ports
EOF
put skills/t/template/.github/workflows/ci.yml <<'EOF'
name: ci
EOF
put skills/t/SKILL.md <<'EOF'
Copies [the template](template/.sandbox/README.md#ports).
EOF
ln -s ../SKILL.md "$repo/skills/a/references/skill-link.md"
expect "allowed: in-skill links, anchors, URLs, placeholders, code, opt-out, template root" 0

# --- Flagged.
fixture outside
put skills/a/SKILL.md <<'EOF'
# A
See [the README](../../README.md) and [b](../b/SKILL.md).
<img src="../../logo.png">
EOF
put skills/b/SKILL.md <<'EOF'
# B
EOF
touch "$repo/README.md" "$repo/logo.png"
expect "links outside the skill" 1 skills/a/SKILL.md:2 skills/a/SKILL.md:2 skills/a/SKILL.md:3

fixture missing
put skills/a/SKILL.md <<'EOF'
# A
See [gone](references/gone.md) and [ref].

[ref]: nope.md
EOF
expect "missing targets" 1 skills/a/SKILL.md:2 skills/a/SKILL.md:4

fixture anchors
put skills/a/SKILL.md <<'EOF'
# A
[no such heading](#nope), [no second dup](other.md#twice-2), [ok](other.md#twice-1).
EOF
put skills/a/other.md <<'EOF'
## Twice
## Twice
EOF
expect "bad anchors, same file and other file" 1 skills/a/SKILL.md:2 skills/a/SKILL.md:2

fixture self-refs
put skills/a/SKILL.md <<'EOF'
# A
See "Setting up" in the gps-skills README.
Read This Repo's README first, or docs/setting-up-a-repo.md.
[abs](/docs/x.md) and [repo path](skills/a/SKILL.md).
Run `skills/a/scripts/x.sh` or `../../scripts/y.sh`.
EOF
put skills/a/scripts/x.sh <<'EOF'
echo "see the plugin's README"
EOF
put skills/a/agents/openai.yaml <<'EOF'
note: see this repository's README
EOF
expect "repo self-references" 1 skills/a/SKILL.md:2 skills/a/SKILL.md:3 skills/a/SKILL.md:3 \
    skills/a/SKILL.md:4 skills/a/SKILL.md:4 skills/a/SKILL.md:5 skills/a/SKILL.md:5 \
    skills/a/scripts/x.sh:1 skills/a/agents/openai.yaml:1

fixture template-escape
put skills/t/template/README.md <<'EOF'
# T
[the skill](../SKILL.md) and [missing](gone.md)
EOF
put skills/t/SKILL.md <<'EOF'
# T
EOF
expect "template/ is its own root" 1 skills/t/template/README.md:2 skills/t/template/README.md:2

fixture symlinks
put skills/a/SKILL.md <<'EOF'
# A
EOF
touch "$repo/README.md"
ln -s ../../README.md "$repo/skills/a/README.md"
ln -s /etc/hosts "$repo/skills/a/hosts"
ln -s ../a/SKILL.md "$repo/skills/a/fine.md"
expect "symlinks outside the skill" 1 skills/a/README.md:1 skills/a/hosts:1

fixture git
put skills/a/SKILL.md <<'EOF'
# A
EOF
put skills/synced/x/SKILL.md <<'EOF'
[ignored](../../../README.md)
EOF
put skills/a/scratch.md <<'EOF'
[ignored too](../../README.md)
EOF
printf 'skills/synced/\nskills/a/scratch.md\n' > "$repo/.gitignore"
git -C "$repo" init -q
expect "gitignored files and skills/synced/ are skipped" 0
put skills/a/new.md <<'EOF'
[untracked](../../README.md)
EOF
expect "untracked files are checked" 1 skills/a/new.md:1

# --- GitHub annotations.
output="$(GITHUB_ACTIONS=true "$checker" "$repo" 2>&1 || true)"
ok=0
if grep -qF '::error file=skills/a/new.md,line=1::' <<< "$output"; then ok=1; fi
report "GitHub annotations" "$ok" "$output"

if [ "$failures" -gt 0 ]; then
    echo "$failures case(s) failed" >&2
    exit 1
fi
echo "all check-skill-refs tests passed"
