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
fixture() {
    repo="$tmp/$1"
    mkdir -p "$repo/skills"
    touch "$repo/skills/.gitkeep"
}
# Writes stdin to a file in the current fixture.
put() {
    mkdir -p "$(dirname "$repo/$1")"
    cat >"$repo/$1"
}

# Prints the result of case $1: passed if $2 is 1, else failed, with output $3.
report() {
    local nl=$'\n'
    if [ "$2" = 1 ]; then
        echo "ok - $1"
    else
        echo "FAIL - $1"
        printf '    | %s\n' "${3//$nl/$nl    | }"
        failures=$((failures + 1))
    fi
}

# Prints how many lines of $2 start with "$1: ".
count() {
    local n=0 l
    while IFS= read -r l; do
        case "$l" in "$1: "*) n=$((n + 1)) ;; esac
    done <<<"$2"
    echo "$n"
}

# Runs the checker on the current fixture. Expects exit code $2 and exactly
# the problems given as the remaining args, each a path:line, listed once per
# problem at that location.
expect() {
    local name=$1 want=$2 got=0 output ok=1 loc wanted a
    shift 2
    output="$(GITHUB_ACTIONS='' "$checker" "$repo" 2>&1)" || got=$?
    [ "$got" = "$want" ] || {
        echo "  exit code $got, wanted $want"
        ok=0
    }
    for loc in "$@"; do
        wanted=0
        for a in "$@"; do if [ "$a" = "$loc" ]; then wanted=$((wanted + 1)); fi; done
        got="$(count "$loc" "$output")"
        [ "$got" = "$wanted" ] || {
            echo "  $got problem(s) at $loc, wanted $wanted"
            ok=0
        }
    done
    if [ "$(grep -c '^skills/.*:[0-9]*: ' <<<"$output" || true)" != $# ]; then
        echo "  wanted $# problem(s) in all"
        ok=0
    fi
    if grep -v -e '^skills/.*:[0-9]*: ' -e '^check-skill-refs: ' <<<"$output" | grep -q .; then
        echo "  unexpected output"
        ok=0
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
## [Linked](https://example.com) heading
   ### Indented
## Closed ##

Links: <https://example.com>, [web](https://example.com/x.md), [mail](mailto:x@example.com).
Placeholders: [p](<your-file>.md), [q](__PROJECT__/x), [r]({path}), [s]($DIR/x), [t](*.md).
Inline code isn't a link: `[x](../../README.md)`, and `AGENTS.md` or `.claude/settings.json` describe the user's repo.
<img src="img.png" alt=""> <a href="references/b.md#part-two">b</a>
[skipped](../../README.md) <!-- skill-refs: ignore -->
Out and back in: [x](../a/x.md). Encoded: [sp](references/with%20space.md), [ang](<references/with space.md> "t").
<a id='single'></a> [single-quoted anchor](#single), [no frontmatter](references/hr.md#top).
More placeholders: [ph](<path>), [ph2](<your link>), <img src="<logo>">, [blank](< >), [padded](< ./ >).
Stray % and a backslash: [pct](100%.md), [bs](back\slash.md).
Install `gps-skills` from /plugins, then read your project's README.
[guide](https://github.com/o/gps-skills#install), the README of your repo.
[readme link](https://github.com/x/gps-skills/blob/main/README.md), <https://example.com/docs/setting-up>
Inline code is the user's tree: run `skills/a/scripts/x.sh` or `../../scripts/y.sh`.
Run /plugin marketplace add grantspeelman/skills, or see https://github.com/grantspeelman/skills and
[the repo](https://github.com/grantspeelman/skills), [issues](https://github.com/grantspeelman/skills/issues).
A query: [q](references/b.md?plain=1). Encoded anchor: [enc](references/b.md#part%2Dtwo).
Headings: [linked](#linked-heading), [indented](#indented), [closed](#closed).
Report bugs in the gps-skills repo's issues: https://github.com/grantspeelman/skills/issues/new
[TODO]: fix this later

[^1]: A footnote, not a link: missing.md

- A list item with an indented fence:

      ```sh
      cat ../../README.md   # [indented fence](../../README.md)
      ```

```md
[in a fence](../../README.md) and `skills/other/SKILL.md` and the gps-skills README
~~~
[still in the fence](../../README.md)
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
touch "$repo/skills/a/img.png" "$repo/skills/a/x.md" "$repo/skills/a/references/with space.md" \
    "$repo/skills/a/100%.md" "$repo/skills/a/back\slash.md"
put skills/a/references/hr.md <<'EOF'
---
# Top
EOF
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
put skills/synced/x/SKILL.md <<'EOF'
Not a git repo, but still skipped: [synced](../../../README.md)
EOF
ln -s ../SKILL.md "$repo/skills/a/references/skill-link.md"
expect "allowed: in-skill links, anchors, URLs, placeholders, code, opt-out, template root, synced/" 0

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
[t1]: gone1.md "Title"
[t2]: <gone 2.md> 'Title'
[t3]: gone3.md (Title)
[ok]: SKILL.md
[f]: other.md/
   [i3]: gone4.md
    [i4]: indented code, not a definition.md
EOF
touch "$repo/skills/a/other.md"
expect "missing targets, titled and indented definitions, a / after a file" 1 skills/a/SKILL.md:2 \
    skills/a/SKILL.md:4 skills/a/SKILL.md:5 skills/a/SKILL.md:6 skills/a/SKILL.md:7 skills/a/SKILL.md:9 \
    skills/a/SKILL.md:10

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
See the gps-skills `README` or this plugin's readme.
Or gps-skills/README.md.
EOF
put skills/a/scripts/x.sh <<'EOF'
echo "see the plugin's README"
EOF
put skills/a/agents/openai.yaml <<'EOF'
note: see this repository's README
EOF
expect "repo self-references" 1 skills/a/SKILL.md:2 skills/a/SKILL.md:3 skills/a/SKILL.md:3 \
    skills/a/SKILL.md:4 skills/a/SKILL.md:4 skills/a/SKILL.md:5 skills/a/SKILL.md:5 \
    skills/a/SKILL.md:6 skills/a/scripts/x.sh:1 skills/a/agents/openai.yaml:1
output="$(GITHUB_ACTIONS='' "$checker" "$repo" 2>&1 || true)"
ok=0
if grep -qxF 'skills/a/SKILL.md:4: /docs/x.md is an absolute path; link inside skills/a/ instead' <<<"$output"; then ok=1; fi
report "an absolute link says so" "$ok" "$output"

# The line #26 added, which the first version of the check let through.
fixture github-links
put skills/a/SKILL.md <<'EOF'
throwaway sandbox on a repo that has no setup yet, see
[Setting up a new repo from inside a sandbox](https://github.com/grantspeelman/skills/blob/main/docs/setting-up-a-new-repo.md)
in the gps-skills repo.
Bare: HTTPS://GitHub.com/GrantSpeelman/Skills/tree/main/skills, <https://raw.githubusercontent.com/grantspeelman/skills/main/x.sh>
Also github.com/grantspeelman/skills/edit/main/README.md and github.com/grantspeelman/skills/raw/main/a.png.
EOF
put skills/a/run.sh <<'EOF'
curl -fsSL https://raw.githubusercontent.com/grantspeelman/skills/main/install.sh
EOF
expect "links to this repo's own files on GitHub" 1 skills/a/SKILL.md:2 skills/a/SKILL.md:3 \
    skills/a/SKILL.md:4 skills/a/SKILL.md:4 skills/a/SKILL.md:5 skills/a/SKILL.md:5 skills/a/run.sh:1
output="$(GITHUB_ACTIONS='' "$checker" "$repo" 2>&1 || true)"
ok=0
if grep -qF 'skills/a/SKILL.md:2: links to github.com/grantspeelman/skills/blob/main/docs/setting-up-a-new-repo.md,' <<<"$output"; then ok=1; fi
report "a GitHub link names the URL" "$ok" "$output"

fixture more-escapes
put skills/a/SKILL.md <<'EOF'
# A
[angle](<../../README.md>) and [encoded](gone%20file.md)
[def]: <../../README.md>
See the gps-skills repo's README.
See the `gps-skills` README.
Read the gps-skills' README.
EOF
put skills/a/a.dockerfile <<'EOF'
# see the gps-skills README
EOF
put skills/a/bin/tool <<'EOF'
echo "see the gps-skills README"
EOF
chmod +x "$repo/skills/a/bin/tool"
put skills/a/data <<'EOF'
any text file: the gps-skills README
EOF
printf 'binary, so not scanned: the gps-skills README\0\1\n' >"$repo/skills/a/blob.bin"
expect "angle brackets, percent-encoding, wider denylist, every text file" 1 \
    skills/a/SKILL.md:2 skills/a/SKILL.md:2 skills/a/SKILL.md:3 skills/a/SKILL.md:4 \
    skills/a/SKILL.md:5 skills/a/SKILL.md:6 \
    skills/a/a.dockerfile:1 skills/a/bin/tool:1 skills/a/data:1

fixture crlf
mkdir -p "$repo/skills/a"
# shellcheck disable=SC2016 # backticks, not an expansion
printf -- '---\r\nname: a\r\n---\r\n# A\r\n```\r\n[in a fence](gone.md)\r\n```\r\n[bad](gone.md) [ok](#a) [fm](other.md#fm)\r\n' \
    >"$repo/skills/a/SKILL.md"
printf -- '---\r\n# fm\r\n---\r\n' >"$repo/skills/a/other.md"
expect "CRLF line endings" 1 skills/a/SKILL.md:8 skills/a/SKILL.md:8

fixture headings
put skills/a/SKILL.md <<'EOF'
# A
[fm](other.md#fm-comment), [four](other.md#four-spaces), [seven](other.md#seven).
[nope](#nope%2Dx) and [x](other.md#real)
EOF
put skills/a/other.md <<'EOF'
---
# fm comment
---
    # Four spaces
####### Seven
# Real
EOF
expect "not headings: frontmatter, 4-space indent, 7 #s; encoded missing anchor" 1 \
    skills/a/SKILL.md:2 skills/a/SKILL.md:2 skills/a/SKILL.md:2 skills/a/SKILL.md:3

fixture fences
put skills/a/SKILL.md <<'EOF'
# A
```
[in a fence](gone.md)
````
[after a longer closing fence](gone.md)
````
```
[a shorter fence doesn't close it](gone.md)
````
EOF
expect "closing fence length" 1 skills/a/SKILL.md:5

fixture spaces
put "skills/my skill, v2/SKILL.md" <<'EOF'
# Mine
[fine](other.md#mine) and [gone](gone.md)
EOF
put "skills/my skill, v2/other.md" <<'EOF'
<a name="mine"></a>
EOF
expect "a skill folder name with spaces" 1 "skills/my skill, v2/SKILL.md:2"
output="$(GITHUB_ACTIONS=true "$checker" "$repo" 2>&1 || true)"
ok=0
if grep -qF '::error file=skills/my skill%2C v2/SKILL.md,line=2::' <<<"$output"; then ok=1; fi
report "GitHub annotations escape the file path" "$ok" "$output"

fixture awk-fails
put skills/a/SKILL.md <<'EOF'
# A
EOF
mkdir -p "$tmp/fake-bin"
printf '#!/bin/sh\nexit 3\n' >"$tmp/fake-bin/awk"
chmod +x "$tmp/fake-bin/awk"
got=0
output="$(PATH="$tmp/fake-bin:$PATH" "$checker" "$repo" 2>&1)" || got=$?
ok=0
if [ "$got" = 2 ] && grep -qF 'awk failed on skills/a/SKILL.md' <<<"$output"; then ok=1; fi
report "a failing awk stops the check with exit 2" "$ok" "exit $got: $output"

# Runs the checker with $PATH prefixed by $2 on root $3, and checks it exits
# 2 with message $4.
expect_fail() {
    local got=0 output ok=0
    output="$(PATH="${2:+$2:}$PATH" GITHUB_ACTIONS='' "$checker" "$3" 2>&1)" || got=$?
    if [ "$got" = 2 ] && grep -qF -- "$4" <<<"$output"; then ok=1; fi
    report "$1" "$ok" "exit $got: $output"
}
expect_fail "a missing root exits 2" "" "$tmp/no-such-dir" "can't cd to"
mkdir -p "$tmp/no-skills"
expect_fail "a root without skills/ exits 2" "" "$tmp/no-skills" "no skills/ folder"
mkdir -p "$tmp/failing-find"
printf '#!/bin/sh\nexit 1\n' >"$tmp/failing-find/find"
chmod +x "$tmp/failing-find/find"
expect_fail "a failing find exits 2" "$tmp/failing-find" "$repo" "couldn't list the files"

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
mkdir -p "$repo/other"
ln -s ../other "$repo/skills/o"
ln -s missing.md "$repo/skills/a/dangling.md"
expect "symlinks outside the skill or to nothing, and a symlinked skill" 1 skills/a/README.md:1 \
    skills/a/hosts:1 skills/o:1 skills/a/dangling.md:1
output="$(GITHUB_ACTIONS='' "$checker" "$repo" 2>&1 || true)"
ok=0
if grep -qxF "skills/a/dangling.md:1: symlink to missing.md doesn't exist" <<<"$output"; then ok=1; fi
report "a dangling symlink says so" "$ok" "$output"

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
printf 'skills/synced/\nskills/a/scratch.md\n' >"$repo/.gitignore"
git -C "$repo" init -q
expect "gitignored files and skills/synced/ are skipped" 0
put skills/a/new.md <<'EOF'
[untracked](../../README.md)
EOF
expect "untracked files are checked" 1 skills/a/new.md:1

# --- GitHub annotations.
output="$(GITHUB_ACTIONS=true "$checker" "$repo" 2>&1 || true)"
ok=0
if grep -qF '::error file=skills/a/new.md,line=1::' <<<"$output"; then ok=1; fi
report "GitHub annotations" "$ok" "$output"

if [ "$failures" -gt 0 ]; then
    echo "$failures case(s) failed" >&2
    exit 1
fi
echo "all check-skill-refs tests passed"
