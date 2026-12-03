#!/usr/bin/env bash
# Checks that every skill only refers to files inside its own folder.
#
# Only skills/ ships when the plugin is installed, so a skill that points at
# the repo's README, docs/ or another skill works in this repo and breaks once
# installed. For each skill folder skills/<name>/ this flags:
#   - Markdown links and images ([x](t), ![x](t), [x]: t, src="t", href="t")
#     that leave the skill folder, don't exist, start with / or skills/, or
#     name an #anchor the target has no heading (GitHub's slug rules) or
#     <a name>/id for;
#   - inline code in Markdown that starts with skills/, or with a ../ that
#     leaves the skill folder;
#   - the phrases in DENYLIST below, in .md, .sh, .yaml and .yml files;
#   - symlinks that point outside their skill folder.
# A skill subfolder named template/ is rendered into a user's repo, so it's
# its own root: its links must stay inside template/.
#
# Skipped: URLs, fenced code blocks, placeholders (<...>, __PROJECT, {, $, *),
# Markdown lines with <!-- skill-refs: ignore --> and other lines with
# skill-refs: ignore. Known limitations: a link is matched only within one
# line; only # headings make anchors (not underlined ones); a heading's
# non-ASCII letters may be dropped from its slug, depending on awk and locale.
#
# Usage: scripts/check-skill-refs.sh [repo-root]
# Prints path:line: reason per problem and exits 1 if there are any. With
# GITHUB_ACTIONS=true it also prints ::error annotations.
set -euo pipefail

# Phrases that only make sense inside this repo (matched case-insensitively).
DENYLIST=(
    'gps-skills README'
    "this repo's README"
    "this repository's README"
    "the plugin's README"
    'docs/setting-up'
)

# Prints a tab-separated record per finding in the file: L (link target),
# C (inline code path), P (denylisted phrase). With mode=anchors it prints the
# file's anchors instead, one per line.
read -r -d '' SCAN_AWK <<'AWK' || true
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
function out(kind, t) { printf "%s\t%d\t%s\n", kind, NR, t }
# URLs and placeholders aren't paths in the skill.
function skippable(t) {
    return t ~ /^[A-Za-z][A-Za-z0-9+.-]*:/ || t ~ /[<>{}$*]/ || index(t, "__PROJECT") > 0
}
function link(t) {
    t = trim(t); sub(/[ \t].*/, "", t)   # drop a "title"
    if (t != "" && !skippable(t)) out("L", t)
}
function code(t) {
    t = trim(t); sub(/[ \t].*/, "", t)
    if ((t ~ /^skills\// || t ~ /^\.\.\//) && !skippable(t)) out("C", t)
}
function deny(   i, l) {
    l = tolower($0)
    for (i = 1; i <= ndeny; i++) if (index(l, denied[i])) out("P", phrase[i])
}
function closes_fence(   s) {
    s = trim($0)
    return s ~ /^(`+|~+)$/ && substr(s, 1, 1) == substr(fence, 1, 1) && length(s) >= length(fence)
}
function anchors(   h, s, a, t) {
    h = $0; sub(/^ ? ? ?/, "", h)
    if (!front && match(h, /^#+([ \t]|$)/) && match(h, /^#+/) && RLENGTH <= 6) {
        sub(/^#+[ \t]*/, "", h); sub(/[ \t]+#+[ \t]*$/, "", h); h = trim(h)
        while (match(h, /\[[^]]*\]\([^)]*\)/)) {   # [text](url) -> text
            t = substr(h, RSTART + 1, RLENGTH - 1); sub(/\]\(.*$/, "", t)
            h = substr(h, 1, RSTART - 1) t substr(h, RSTART + RLENGTH)
        }
        gsub(/<[^>]*>/, "", h)
        s = tolower(h); gsub(/[^[:alnum:] _-]/, "", s); gsub(/ /, "-", s)
        if (seen[s]++) print s "-" (seen[s] - 1); else print s
    }
    s = $0
    while (match(s, /(name|id)="[^"]*"/)) {
        a = substr(s, RSTART, RLENGTH); sub(/^[^"]*"/, "", a); sub(/"$/, "", a)
        print tolower(a)
        s = substr(s, RSTART + RLENGTH)
    }
}
function scan(   s, rest, a) {
    deny()
    s = $0; rest = ""
    while (match(s, /`[^`]*`/)) {   # inline code: check its path, then blank it
        code(substr(s, RSTART + 1, RLENGTH - 2))
        rest = rest substr(s, 1, RSTART - 1) " "; s = substr(s, RSTART + RLENGTH)
    }
    s = rest s; rest = s
    if (match(s, /^ ? ? ?\[[^]]+\]:[ \t]*/)) link(substr(s, RSTART + RLENGTH))
    while (match(s, /\]\([^)]*\)/)) {
        link(substr(s, RSTART + 2, RLENGTH - 3)); s = substr(s, RSTART + RLENGTH)
    }
    s = rest
    while (match(s, /(src|href)=("[^"]*"|'[^']*')/)) {
        a = substr(s, RSTART, RLENGTH); sub(/^[a-z]*=./, "", a)
        link(substr(a, 1, length(a) - 1)); s = substr(s, RSTART + RLENGTH)
    }
}
BEGIN {
    n = split(ENVIRON["SKILL_REFS_DENY"], all, "\n")
    for (i = 1; i <= n; i++) if (all[i] != "") { phrase[++ndeny] = all[i]; denied[ndeny] = tolower(all[i]) }
}
mode == "text" { if (!index($0, "skill-refs: ignore")) deny(); next }
fence != "" { if (closes_fence()) fence = ""; next }
match($0, /^ ? ? ?(```+|~~~+)/) { fence = trim(substr($0, RSTART, RLENGTH)); next }
NR == 1 && /^---[ \t]*$/ { front = 1; next }
front && /^---[ \t]*$/ { front = 0; next }
mode == "anchors" { anchors(); next }
index($0, "<!-- skill-refs: ignore -->") { next }
{ scan() }
AWK

root="$(cd "${1:-"$(dirname "$0")/.."}" && pwd -P)"
cd "$root"
SKILL_REFS_DENY="$(printf '%s\n' "${DENYLIST[@]}")"
export SKILL_REFS_DENY
problems=0

problem() { # file line reason
    printf '%s:%s: %s\n' "$1" "$2" "$3"
    if [ "${GITHUB_ACTIONS:-}" = true ]; then
        printf '::error file=%s,line=%s::%s\n' "$1" "$2" "${3//%/%25}"
    fi
    problems=$((problems + 1))
}

# Sets REPLY to repo-relative path $1 with . and .. resolved, without following
# symlinks. A path that climbs above the repo keeps its leading ../.
normalize() {
    local seg out=() segs
    IFS=/ read -ra segs <<< "$1"
    for seg in "${segs[@]}"; do
        case "$seg" in
            '' | .) ;;
            ..) if [ ${#out[@]} -gt 0 ] && [ "${out[${#out[@]}-1]}" != .. ]; then
                    unset 'out[${#out[@]}-1]'
                else
                    out+=(..)
                fi ;;
            *) out+=("$seg") ;;
        esac
    done
    local IFS=/
    REPLY="${out[*]}"
}

# Sets ROOT to the folder file $1 must stay inside: its skill, or the skill's
# template/ folder.
root_of() {
    local name sub rest
    IFS=/ read -r _ name sub rest <<< "$1"
    ROOT="skills/$name"
    if [ "$sub" = template ] && [ -n "$rest" ]; then ROOT="$ROOT/template"; fi
}

inside() { case "$1/" in "$2"/*) return 0 ;; *) return 1 ;; esac; }

check_link() { # file line target
    local file=$1 line=$2 t=$3 path frag="" target anchors
    root_of "$file"
    path=${t%%#*}
    if [[ $t == *#* ]]; then frag=${t#*#}; fi
    path=${path%%\?*}
    case "$path" in
        /*) problem "$file" "$line" "$t is an absolute path; link inside $ROOT/ instead"; return ;;
        skills/*) problem "$file" "$line" "$t is a repo path; link relative to this file, inside $ROOT/"; return ;;
    esac
    if [ -z "$path" ]; then
        target=$file
    else
        normalize "${file%/*}/$path"
        target=$REPLY
        if ! inside "$target" "$ROOT"; then
            problem "$file" "$line" "$t points outside $ROOT/, which is all that ships"
            return
        fi
        if [ ! -e "$target" ]; then
            problem "$file" "$line" "$t doesn't exist"
            return
        fi
    fi
    if [ -n "$frag" ] && [[ $target == *.md ]] && [ -f "$target" ]; then
        # Not piped straight into grep -q, which can exit before awk is done.
        anchors="$(awk -v mode=anchors "$SCAN_AWK" "$target")"
        if ! grep -qxF -- "${frag,,}" <<< "$anchors"; then
            problem "$file" "$line" "$t: $target has no heading or anchor #$frag"
        fi
    fi
}

check_code() { # file line path
    root_of "$1"
    case "$3" in
        skills/*) problem "$1" "$2" "\`$3\` is a repo path, which isn't there once installed"; return ;;
    esac
    normalize "${1%/*}/$3"
    if ! inside "$REPLY" "$ROOT"; then
        problem "$1" "$2" "\`$3\` points outside $ROOT/, which is all that ships"
    fi
}

check_symlink() { # file
    local dest
    dest="$(readlink "$1")"
    root_of "$1"
    case "$dest" in
        /*) problem "$1" 1 "symlink to absolute path $dest; it won't exist once installed"; return ;;
    esac
    normalize "${1%/*}/$dest"
    if ! inside "$REPLY" "$ROOT"; then
        problem "$1" 1 "symlink to $dest points outside $ROOT/, which is all that ships"
    fi
}

# Tracked and untracked files, without gitignored ones (like skills/synced/).
list_files() {
    if [ "$(git rev-parse --show-toplevel 2>/dev/null || true)" = "$root" ]; then
        git ls-files -z --cached --others --exclude-standard -- skills
    else
        find skills -mindepth 2 \( -type f -o -type l \) -print0
    fi
}

checked=0
while IFS= read -r -d '' f; do
    case "$f" in skills/synced/*) continue ;; skills/*/*) ;; *) continue ;; esac
    if [ -L "$f" ]; then check_symlink "$f"; continue; fi
    case "$f" in
        *.md) mode=md ;;
        *.sh | *.yaml | *.yml) mode=text ;;
        *) continue ;;
    esac
    [ -f "$f" ] || continue
    checked=$((checked + 1))
    while IFS=$'\t' read -r kind line t; do
        case "$kind" in
            L) check_link "$f" "$line" "$t" ;;
            C) check_code "$f" "$line" "$t" ;;
            P) problem "$f" "$line" "mentions \"$t\", which isn't installed with the skill" ;;
        esac
    done < <(awk -v mode="$mode" "$SCAN_AWK" "$f")
done < <(list_files)

if [ "$problems" -gt 0 ]; then
    echo "check-skill-refs: $problems problem(s) in $checked files under skills/" >&2
    exit 1
fi
echo "check-skill-refs: ok, $checked files under skills/ only refer inside their skill"
