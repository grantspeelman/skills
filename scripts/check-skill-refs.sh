#!/usr/bin/env bash
# Checks that each skill only refers to files inside its own folder: only
# skills/ ships with the plugin, so a link to the repo's README, docs/ or
# another skill breaks once installed. For each skills/<name>/ it flags:
#   - Markdown links, images, [x]: t definitions and src=/href= that leave
#     the skill, start with / or skills/, don't exist, end in / on a file, or
#     name a missing #anchor (GitHub's heading slugs, <a name>, id);
#   - links or bare URLs to this repo's own files on GitHub (REPO_SLUG's
#     blob/, tree/, raw/, edit/ or raw.githubusercontent.com), which drift
#     from the installed skill; the repo's home page is fine;
#   - symlinks that point outside their skill (or, for a skill, outside
#     skills/), or at nothing;
#   - lines matching DENYLIST, in Markdown and every other text file (grep -I
#     decides what's text). It's a short list of known phrases, not a general
#     guard.
# A skill's template/ folder is rendered into a user's repo, so it's its own
# root. Skipped: other URLs, fenced code, placeholders (<...>, __PROJECT, {,
# $, *), and lines with skill-refs: ignore (in Markdown,
# <!-- skill-refs: ignore -->). Inline code isn't checked for paths: it
# usually names something in the user's working directory, not the skill.
#
# Limitations: a link must fit on one line, and its target can't contain ( or
# ); only # headings make anchors; fences inside blockquotes aren't
# recognised; mawk (Ubuntu's default awk, so CI's), or a non-UTF-8 locale,
# drops non-ASCII letters from heading slugs, so anchors to such headings may
# be wrongly flagged; a denylisted phrase that wraps onto the next line isn't
# caught.
#
# Usage: scripts/check-skill-refs.sh [repo-root]
# Prints path:line: reason per problem and exits 1 if there are any, or 2 if
# the check itself fails (no such root, no skills/ folder, a failing git,
# find or awk). With GITHUB_ACTIONS=true it also prints ::error lines.
set -eEuo pipefail
trap 'exit 2' ERR

# This repo on GitHub (owner/name), for the rule on links to its own files.
# A fork changes this.
REPO_SLUG=grantspeelman/skills

# Extended regexes, matched against the lowercased line with URLs removed.
DENYLIST=(
    "\`?gps-skills\`?('s?)?( (repo|repository|plugin)('s)?)?[ /]\`?readme"
    "this repo's readme"
    "this repository's readme"
    "this plugin's readme"
    "the plugin's readme"
    "in the \`?gps-skills\`? (repo|repository)([^'a-z]|$)"
    'docs/setting-up'
)

# Prints a tab-separated record per finding in the file: L (link target),
# G (link to this repo's files on GitHub), P (denylisted text). With
# mode=anchors it prints the file's anchors instead, one per line.
read -r -d '' SCAN_AWK <<'AWK' || true
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
# s without its leading spaces if there are at most 3 (mawk mishandles
# / ? ? ?/), else "" so that it won't match a heading or definition.
function unindent(s) { match(s, /^ */); return RLENGTH <= 3 ? substr(s, RLENGTH + 1) : "" }
function out(kind, t) { printf "%s\t%d\t%s\n", kind, NR, t }
# URLs and placeholders aren't paths in the skill.
function skippable(t) {
    return t ~ /^[A-Za-z][A-Za-z0-9+.-]*:/ || t ~ /[<>{}$*]/ || index(t, "__PROJECT") > 0
}
function link(t) {
    t = trim(t)
    # <target>, which may hold spaces, or target "title"
    if (match(t, /^<[^<>]*>/) && (RLENGTH == length(t) || substr(t, RLENGTH + 1, 1) ~ /[ \t]/)) {
        t = trim(substr(t, 2, RLENGTH - 2))
        if (t !~ /[\/.]/) return   # a <placeholder>, not a path
    } else
        sub(/[ \t].*/, "", t)
    if (t != "" && !skippable(t)) out("L", t)
}
# [label]: target, where the target ends the line or is followed by a title,
# so prose like [TODO]: fix this later isn't taken for one.
function definition(t,   rest) {
    if (match(t, /^<[^<>]*>/) || match(t, /^[^ \t]+/)) {
        rest = trim(substr(t, RLENGTH + 1))
        if (rest == "" || rest ~ /^("[^"]*"|'[^']*'|\([^)]*\))$/) link(substr(t, 1, RLENGTH))
    }
}
function deny(   i, s, l) {
    # Links to this repo's own files on GitHub, before URLs are removed.
    s = $0; l = tolower(s)
    while (match(l, github)) {
        out("G", substr(s, RSTART, RLENGTH))
        s = substr(s, RSTART + RLENGTH); l = substr(l, RSTART + RLENGTH)
    }
    s = $0; gsub(/[A-Za-z]+:\/\/[^ )>]*/, "", s); l = tolower(s)
    for (i = 1; i <= ndeny; i++) if (match(l, denied[i])) out("P", substr(s, RSTART, RLENGTH))
}
function closes_fence(   s) {
    s = trim($0)
    return s ~ /^(`+|~+)$/ && substr(s, 1, 1) == substr(fence, 1, 1) && length(s) >= length(fence)
}
# Whether the file has a closing --- after the opening one on line 1.
function has_front(   l, found) {
    getline l < FILENAME   # line 1
    while ((getline l < FILENAME) > 0) {
        sub(/\r$/, "", l)
        if (l ~ /^---[ \t]*$/) { found = 1; break }
    }
    close(FILENAME)
    return found
}
function anchors(   h, s, a, t) {
    h = unindent($0)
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
    while (match(s, /(name|id)=("[^"]*"|'[^']*')/)) {
        a = substr(s, RSTART, RLENGTH); sub(/^[a-z]*=./, "", a)
        print tolower(substr(a, 1, length(a) - 1))
        s = substr(s, RSTART + RLENGTH)
    }
}
function scan(   s, rest, a) {
    deny()
    # Blank inline code: it isn't a link, and paths in it aren't checked.
    s = $0; rest = ""
    while (match(s, /`[^`]*`/)) {
        rest = rest substr(s, 1, RSTART - 1) " "; s = substr(s, RSTART + RLENGTH)
    }
    s = rest s; rest = s
    # [label]: target, but not a [^footnote]: definition
    a = unindent(s)
    if (match(a, /^\[[^]^][^]]*\]:[ \t]*/)) definition(substr(a, RSTART + RLENGTH))
    # link() calls match() too, so take what's needed before calling it.
    while (match(s, /\]\([^)]*\)/)) {
        a = substr(s, RSTART + 2, RLENGTH - 3); s = substr(s, RSTART + RLENGTH); link(a)
    }
    s = rest
    while (match(s, /(src|href)=("[^"]*"|'[^']*')/)) {
        a = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
        sub(/^[a-z]*=./, "", a); link(substr(a, 1, length(a) - 1))
    }
}
BEGIN {
    n = split(ENVIRON["SKILL_REFS_DENY"], all, "\n")
    for (i = 1; i <= n; i++) if (all[i] != "") denied[++ndeny] = tolower(all[i])
    slug = ENVIRON["SKILL_REFS_SLUG"]
    github = "(github\\.com/" slug "/(blob|tree|raw|edit)|raw\\.githubusercontent\\.com/" slug ")/[^] \t)>\"'`]*"
}
{ sub(/\r$/, "") }   # CRLF line endings
mode == "text" { if (!index($0, "skill-refs: ignore")) deny(); next }
fence != "" { if (closes_fence()) fence = ""; next }
match($0, /^[ \t]*(```+|~~~+)/) { fence = trim(substr($0, RSTART, RLENGTH)); next }
NR == 1 && /^---[ \t]*$/ && has_front() { front = 1; next }
front && /^---[ \t]*$/ { front = 0; next }
mode == "anchors" { anchors(); next }
index($0, "<!-- skill-refs: ignore -->") { next }
{ scan() }
AWK

root="${1:-"$(dirname "$0")/.."}"
if ! cd "$root" 2>/dev/null; then
    echo "check-skill-refs: can't cd to $root" >&2
    exit 2
fi
root="$(pwd -P)"
if [ ! -d skills ]; then
    echo "check-skill-refs: no skills/ folder in $root" >&2
    exit 2
fi
SKILL_REFS_DENY="$(printf '%s\n' "${DENYLIST[@]}")"
SKILL_REFS_SLUG="$(printf '%s' "$REPO_SLUG" | tr '[:upper:]' '[:lower:]' | sed 's/\./\\./g')"
export SKILL_REFS_DENY SKILL_REFS_SLUG
problems=0

# Scratch space: the file list and each target's anchors, cached as
# $work/anchors/<target path>.
work="$(mktemp -d)"
if [ -z "$work" ] || [ ! -d "$work" ]; then
    echo "check-skill-refs: mktemp failed" >&2
    exit 2
fi
trap 'rm -rf "$work"' EXIT

# Runs the scanner in mode $1 on file $2 and sets REPLY to its output, or
# stops the check with exit 2 if awk fails.
scan_file() {
    REPLY="$(awk -v mode="$1" "$SCAN_AWK" "$2")" || {
        echo "check-skill-refs: awk failed on $2" >&2
        exit 2
    }
}

# Sets REPLY to $1 with each %XX decoded. A stray % and backslashes stay as
# they are.
decode() {
    local s=$1 out="" ch re='%([0-9A-Fa-f][0-9A-Fa-f])'
    while [[ $s =~ $re ]]; do
        out="$out${s%%"${BASH_REMATCH[0]}"*}"
        printf -v ch '%b' "\\x${BASH_REMATCH[1]}"
        out="$out$ch"
        s=${s#*"${BASH_REMATCH[0]}"}
    done
    REPLY="$out$s"
}

# GitHub's escaping for workflow command properties.
escape_prop() {
    local s=${1//%/%25} cr=$'\r' nl=$'\n'
    s=${s//$cr/%0D}
    s=${s//$nl/%0A}
    s=${s//:/%3A}
    s=${s//,/%2C}
    REPLY=$s
}

problem() { # file line reason
    printf '%s:%s: %s\n' "$1" "$2" "$3"
    if [ "${GITHUB_ACTIONS:-}" = true ]; then
        escape_prop "$1"
        printf '::error file=%s,line=%s::%s\n' "$REPLY" "$2" "${3//%/%25}"
    fi
    problems=$((problems + 1))
}

# Sets REPLY to repo-relative path $1 with . and .. resolved, without following
# symlinks. A path that climbs above the repo keeps its leading ../.
normalize() {
    local seg out=() segs
    IFS=/ read -ra segs <<<"$1"
    for seg in "${segs[@]}"; do
        case "$seg" in
            '' | .) ;;
            ..) if [ ${#out[@]} -gt 0 ] && [ "${out[${#out[@]} - 1]}" != .. ]; then
                unset 'out[${#out[@]}-1]'
            else
                out+=(..)
            fi ;;
            *) out+=("$seg") ;;
        esac
    done
    local IFS=/
    REPLY="${out[*]+"${out[*]}"}"
}

# Sets ROOT to the folder file $1 must stay inside: its skill, the skill's
# template/ folder, or skills/ for a skill folder itself.
root_of() {
    local name sub rest
    IFS=/ read -r _ name sub rest <<<"$1"
    ROOT="skills/$name"
    if [ -z "$sub" ]; then ROOT=skills; fi
    if [ "$sub" = template ] && [ -n "$rest" ]; then ROOT="$ROOT/template"; fi
}

inside() { case "$1/" in "$2"/*) return 0 ;; *) return 1 ;; esac; }

check_link() { # file line target
    local file=$1 line=$2 t=$3 path frag="" target
    root_of "$file"
    path=${t%%#*}
    if [[ $t == *#* ]]; then frag=${t#*#}; fi
    path=${path%%\?*}
    decode "$path"
    path=$REPLY
    case "$path" in
        /*)
            problem "$file" "$line" "$t is an absolute path; link inside $ROOT/ instead"
            return
            ;;
        skills/*)
            problem "$file" "$line" "$t is a repo path; link relative to this file, inside $ROOT/"
            return
            ;;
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
        if [[ $path == */ ]] && [ ! -d "$target" ]; then
            problem "$file" "$line" "$t ends in /, but $target is a file"
            return
        fi
    fi
    if [ -n "$frag" ] && [[ $target == *.md ]] && [ -f "$target" ]; then
        anchors_of "$target"
        decode "$frag"
        if ! grep -qxF -- "$(printf '%s' "$REPLY" | tr '[:upper:]' '[:lower:]')" "$ANCHORS"; then
            problem "$file" "$line" "$t: $target has no heading or anchor #$frag"
        fi
    fi
}

# Sets ANCHORS to a file listing the anchors of Markdown file $1, scanning it
# only the first time.
anchors_of() {
    ANCHORS="$work/anchors/$1"
    if [ ! -f "$ANCHORS" ]; then
        scan_file anchors "$1"
        mkdir -p "${ANCHORS%/*}"
        printf '%s\n' "$REPLY" >"$ANCHORS"
    fi
}

check_symlink() { # file
    local dest
    dest="$(readlink "$1")"
    root_of "$1"
    case "$dest" in
        /*)
            problem "$1" 1 "symlink to absolute path $dest; it won't exist once installed"
            return
            ;;
    esac
    normalize "${1%/*}/$dest"
    if ! inside "$REPLY" "$ROOT"; then
        problem "$1" 1 "symlink to $dest points outside $ROOT/, which is all that ships"
    elif [ ! -e "$1" ]; then
        problem "$1" 1 "symlink to $dest doesn't exist"
    fi
}

# Tracked and untracked files, without gitignored ones (like skills/synced/).
list_files() {
    if [ "$(git rev-parse --show-toplevel 2>/dev/null || true)" = "$root" ]; then
        git ls-files -z --cached --others --exclude-standard -- skills
    else
        find skills -mindepth 1 \( -type f -o -type l \) -print0
    fi
}

if ! list_files >"$work/files"; then
    echo "check-skill-refs: couldn't list the files under skills/" >&2
    exit 2
fi
checked=0
while IFS= read -r -d '' f; do
    case "$f" in skills/synced | skills/synced/*) continue ;; skills/?*) ;; *) continue ;; esac
    if [ -L "$f" ]; then
        check_symlink "$f"
        continue
    fi
    case "$f" in skills/*/*) ;; *) continue ;; esac # e.g. skills/.gitkeep
    [ -f "$f" ] || continue
    case "$f" in
        *.md) mode=md ;;
        *) # Any other text file; grep -I skips binary (and empty) ones.
            rc=0
            grep -Iq . -- "$f" || rc=$?
            case "$rc" in
                0) mode=text ;;
                1) continue ;;
                *)
                    echo "check-skill-refs: grep failed on $f" >&2
                    exit 2
                    ;;
            esac
            ;;
    esac
    checked=$((checked + 1))
    scan_file "$mode" "$f"
    while IFS=$'\t' read -r kind line t; do
        case "$kind" in
            L) check_link "$f" "$line" "$t" ;;
            G) problem "$f" "$line" "links to $t, a path in this repo on GitHub, which drifts from the installed skill; ship it in the skill and link to it relatively" ;;
            P) problem "$f" "$line" "mentions \"$t\", which isn't installed with the skill" ;;
        esac
    done <<<"$REPLY"
done <"$work/files"

if [ "$problems" -gt 0 ]; then
    echo "check-skill-refs: $problems problem(s) in $checked files under skills/" >&2
    exit 1
fi
echo "check-skill-refs: ok, $checked files under skills/ only refer inside their skill"
