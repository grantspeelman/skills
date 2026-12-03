#!/usr/bin/env bash
# Checks that each skill only refers to files inside its own folder: only
# skills/ ships with the plugin, so a link to the repo's README, docs/ or
# another skill breaks once installed. For each skills/<name>/ it flags:
#   - Markdown links, images, [x]: t definitions and src=/href= that leave
#     the skill, start with / or skills/, don't exist, or name a missing
#     #anchor (GitHub's heading slugs, <a name>, id);
#   - inline code starting with skills/, or with a ../ that leaves the skill;
#   - symlinks that point outside their skill (or, for a skill, outside skills/);
#   - lines matching DENYLIST, in Markdown, YAML, shell, dockerfiles and other
#     executables. It's a short list of known phrases, not a general guard.
# A skill's template/ folder is rendered into a user's repo, so it's its own
# root. Skipped: URLs, fenced code, placeholders (<...>, __PROJECT, {, $, *),
# and lines with skill-refs: ignore (in Markdown, <!-- skill-refs: ignore -->).
#
# Limitations: a link must fit on one line, and its target can't contain ( or
# ); only # headings make anchors; fences inside blockquotes aren't
# recognised; mawk (Ubuntu's default awk, so CI's) drops non-ASCII letters
# from heading slugs, so anchors to such headings may be wrongly flagged; a
# denylisted phrase that wraps onto the next line isn't caught.
#
# Usage: scripts/check-skill-refs.sh [repo-root]
# Prints path:line: reason per problem and exits 1 if there are any (2 if the
# check itself fails). With GITHUB_ACTIONS=true it also prints ::error lines.
set -euo pipefail

# Extended regexes, matched against the lowercased line with URLs removed.
DENYLIST=(
    "\`?gps-skills\`?('s?)?( (repo|repository|plugin)('s)?)? readme"
    "this repo's readme"
    "this repository's readme"
    "the plugin's readme"
    'docs/setting-up'
)

# Prints a tab-separated record per finding in the file: L (link target),
# C (inline code path), P (denylisted text). With mode=anchors it prints the
# file's anchors instead, one per line.
read -r -d '' SCAN_AWK <<'AWK' || true
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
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
function code(t) {
    t = trim(t); sub(/[ \t].*/, "", t)
    if ((t ~ /^skills\// || t ~ /^\.\.\//) && !skippable(t)) out("C", t)
}
function deny(   i, s, l) {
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
    while ((getline l < FILENAME) > 0) if (l ~ /^---[ \t]*$/) { found = 1; break }
    close(FILENAME)
    return found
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
    while (match(s, /(name|id)=("[^"]*"|'[^']*')/)) {
        a = substr(s, RSTART, RLENGTH); sub(/^[a-z]*=./, "", a)
        print tolower(substr(a, 1, length(a) - 1))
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
    # [label]: target, but not a [^footnote]: definition
    if (match(s, /^ ? ? ?\[[^]^][^]]*\]:[ \t]*/)) link(substr(s, RSTART + RLENGTH))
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
}
mode == "text" { if (!index($0, "skill-refs: ignore")) deny(); next }
fence != "" { if (closes_fence()) fence = ""; next }
match($0, /^[ \t]*(```+|~~~+)/) { fence = trim(substr($0, RSTART, RLENGTH)); next }
NR == 1 && /^---[ \t]*$/ && has_front() { front = 1; next }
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
    s=${s//$cr/%0D}; s=${s//$nl/%0A}; s=${s//:/%3A}; s=${s//,/%2C}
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
    REPLY="${out[*]+"${out[*]}"}"
}

# Sets ROOT to the folder file $1 must stay inside: its skill, the skill's
# template/ folder, or skills/ for a skill folder itself.
root_of() {
    local name sub rest
    IFS=/ read -r _ name sub rest <<< "$1"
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
        scan_file anchors "$target"
        if ! grep -qxF -- "$(printf '%s' "$frag" | tr '[:upper:]' '[:lower:]')" <<< "$REPLY"; then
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
        find skills -mindepth 1 \( -type f -o -type l \) -print0
    fi
}

checked=0
while IFS= read -r -d '' f; do
    case "$f" in skills/synced | skills/synced/*) continue ;; skills/?*) ;; *) continue ;; esac
    if [ -L "$f" ]; then check_symlink "$f"; continue; fi
    case "$f" in skills/*/*) ;; *) continue ;; esac   # e.g. skills/.gitkeep
    [ -f "$f" ] || continue
    case "$f" in
        *.md) mode=md ;;
        *.sh | *.yaml | *.yml | *.dockerfile | */Dockerfile) mode=text ;;
        *) case "${f##*/}" in *.*) continue ;; esac
           [ -x "$f" ] || continue
           mode=text ;;
    esac
    checked=$((checked + 1))
    scan_file "$mode" "$f"
    while IFS=$'\t' read -r kind line t; do
        case "$kind" in
            L) check_link "$f" "$line" "$t" ;;
            C) check_code "$f" "$line" "$t" ;;
            P) problem "$f" "$line" "mentions \"$t\", which isn't installed with the skill" ;;
        esac
    done <<< "$REPLY"
done < <(list_files)

if [ "$problems" -gt 0 ]; then
    echo "check-skill-refs: $problems problem(s) in $checked files under skills/" >&2
    exit 1
fi
echo "check-skill-refs: ok, $checked files under skills/ only refer inside their skill"
