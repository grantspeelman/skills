#!/bin/bash
# Claude Code Stop hook: at the end of each turn, lints the changed files and
# runs only the checks related to them, so the agent gets the feedback CI
# (.github/workflows/skills.yml and .github/workflows/sbx-ci.yml) would give in
# a couple of seconds, while it can still fix things.
#
# Changed files are the uncommitted ones (staged, unstaged and untracked but
# not ignored) plus those changed by commits on this branch since it left the
# upstream default branch (origin/HEAD, else origin/main), as agents often
# commit within a turn. Each check runs only when the change touches it, on
# the changed files of its kind, as scripts/lint-files.sh picks them for CI's
# scripts/lint.sh (with the same settings files):
#   • shell files (*.sh, *.bash, or a bash, sh, dash or ksh #! line): bash -n,
#     ShellCheck --severity=warning and shfmt -d (.editorconfig);
#   • Markdown: rumdl check and rumdl fmt --check (.rumdl.toml);
#   • YAML: yamlfmt -lint (.yamlfmt) and ryl (.ryl.toml);
#   • workflows (.github/workflows/, also in a skill's template/): actionlint,
#     with the pinned ShellCheck on their run: blocks;
#   • Dockerfiles: hadolint (.hadolint.yaml);
#   • a linter's settings file (or scripts/lint-files.sh): that linter on
#     every tracked file of its kind as well;
#   • mise.toml or mise.lock: every linter on every tracked file of its kind
#     (a linter bump can add rules), and mise lock --check;
#   • scripts/check-skill-refs.sh or its tests: scripts/test-check-skill-refs.sh;
#   • skills/ or the checker: scripts/check-skill-refs.sh;
#   • any change: gitleaks on the changed content only (the unstaged and
#     staged diffs, the branch's new commits and the untracked files).
# Without an origin default branch, the branch's commits drop out: only
# uncommitted changes count. Files over 1 MB aren't linted or scanned, so a
# big build artifact can't stall the turn. The checks run in parallel; their
# output is reported in this order. Outside a git work tree, or before the
# first commit, it does nothing.
#
# On a failure it exits 2 with a report on stderr, which Claude Code feeds back
# to the agent. Otherwise it exits 0 silently. stop_hook_active (the agent is
# already continuing because of this hook) exits 0 at once, so it can't loop.
# The linters and gitleaks are the versions mise.toml pins (`mise which`; see
# session-start.sh), else ones on PATH that aren't mise shims. A missing tool,
# or mise.toml not trusted by mise, skips its check with a note on stderr; the
# hook never runs `mise trust` itself.
# STOP_CHECKS_VERBOSE=1 also lists each check run, with its time, on stderr.
# stdout stays empty.
set -euo pipefail

payload="$(cat)"
active='"stop_hook_active"[[:space:]]*:[[:space:]]*true'
if [[ $payload =~ $active ]]; then exit 0; fi

exec 1>&2
cd "${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}" 2>/dev/null || exit 0
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || exit 0
head="$(git rev-parse -q --verify 'HEAD^{commit}')" || exit 0
repo="$(pwd)"

note() { echo "stop-checks: $*"; }
verbose() { if [ "${STOP_CHECKS_VERBOSE:-}" = 1 ]; then note "$@"; fi; }
max_bytes=1048576
small() { [ "$(wc -c <"$1")" -le "$max_bytes" ]; }

# mise may live in ~/.local/bin, which a Stop hook's PATH can lack.
PATH="$PATH:$HOME/.local/bin"
shims="${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}/shims"
mise_state=ok
if ! command -v mise >/dev/null 2>&1; then
    mise_state=missing
elif mise trust --show 2>/dev/null | grep -q ': untrusted$'; then
    mise_state=untrusted
fi
shims_real="$(cd -P -- "$shims" 2>/dev/null && pwd)" || shims_real=""
# True when path $1 is a mise shim, or links to one or to mise, through any
# chain of symlinks (such as the sandbox's ~/.local/bin links to the shims).
# A shim fails when mise.toml isn't trusted or its version isn't installed.
is_shim() {
    local p="$1" d real target hops=0
    while :; do
        d="$(dirname -- "$p")"
        real="$(cd -P -- "$d" 2>/dev/null && pwd)" || real=""
        if [ "$d" = "$shims" ] || { [ -n "$real" ] && [ "$real" = "$shims_real" ]; }; then return 0; fi
        [ -L "$p" ] || break
        target="$(readlink -- "$p")" || return 0
        case "$target" in /*) p="$target" ;; *) p="$d/$target" ;; esac
        hops=$((hops + 1))
        [ "$hops" -lt 40 ] || return 0 # a symlink loop: unusable anyway
    done
    [ "$(basename -- "$p")" = mise ]
}
# Prints tool $1's path: the version mise.toml pins, else one on PATH that
# isn't a mise shim (a shim fails when mise.toml isn't trusted).
tool_path() {
    local p dir dirs
    if [ "$mise_state" = ok ] && p="$(mise which "$1" 2>/dev/null)" && [ -x "$p" ]; then
        echo "$p"
        return 0
    fi
    IFS=: read -ra dirs <<<"$PATH"
    for dir in "${dirs[@]}"; do
        p="$dir/$1"
        if [ ! -x "$p" ] || [ -d "$p" ] || is_shim "$p"; then continue; fi
        echo "$p"
        return 0
    done
    return 1
}
# Why tool $1 is missing, for the note.
why_missing() {
    # mise.toml pins ryl for linux and macos/arm64 only.
    if [ "$1" = ryl ] && [ "$(uname -sm 2>/dev/null)" = "Darwin x86_64" ]; then
        echo "ryl isn't available for this platform (no Intel macOS build; see mise.toml)"
        return 0
    fi
    case "$mise_state" in
        untrusted) echo "$1 not found and mise config not trusted; run \`mise trust\`" ;;
        missing) echo "$1 not found (install mise, then run \`mise install\`)" ;;
        *) echo "$1 not found; run \`mise install\`" ;;
    esac
}

# The base: where this branch left the upstream default branch, else HEAD
# (as a SHA, so there's no empty HEAD..HEAD scan).
upstream="$(git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || echo origin/main)"
base="$head"
if git rev-parse -q --verify "$upstream^{commit}" >/dev/null; then
    base="$(git merge-base "$upstream" HEAD 2>/dev/null || echo "$head")"
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# All changed paths, deleted ones included (deleting a skill's file can break
# its links), NUL-separated: tracked changes since the base, and untracked.
# The listing goes through temp files, so a failing git is reported, not
# taken as no changes.
if ! git diff -z --name-only --no-renames "$base" -- >"$tmp/changed" 2>"$tmp/changed.err" \
    || ! git ls-files -z --others --exclude-standard >"$tmp/untracked-list" 2>>"$tmp/changed.err" \
    || ! sort -zu "$tmp/changed" "$tmp/untracked-list" >"$tmp/changed.sorted" 2>>"$tmp/changed.err"; then
    printf 'stop-checks: listing the changed files failed, so no checks ran; fix it, or say why not:\n\n%s\n' "$(cat "$tmp/changed.err")"
    exit 2
fi
changed=()
while IFS= read -r -d '' f; do changed+=("$f"); done <"$tmp/changed.sorted"
[ "${#changed[@]}" -gt 0 ] || exit 0

lintable=() # existing changed files to lint, by kind below
existing=0  # whether any changed path still exists
run_ref_tests=0
run_refs=0
run_mise=0
# Kinds (as scripts/lint-files.sh names them) whose linter settings changed,
# so every tracked file of that kind is linted.
all_kinds=" "
for f in "${changed[@]}"; do
    case "$f" in
        scripts/check-skill-refs.sh)
            run_ref_tests=1
            run_refs=1
            ;;
        scripts/test-check-skill-refs.sh) run_ref_tests=1 ;;
        skills/*) run_refs=1 ;;
        mise.toml | mise.lock)
            run_mise=1
            all_kinds+="shell markdown yaml workflow dockerfile "
            ;;
        .editorconfig) all_kinds+="shell " ;;
        .rumdl.toml) all_kinds+="markdown " ;;
        .yamlfmt | .ryl.toml) all_kinds+="yaml " ;;
        .hadolint.yaml) all_kinds+="dockerfile " ;;
        scripts/lint-files.sh) all_kinds+="shell markdown yaml workflow dockerfile " ;;
    esac
    # Only existing regular files are linted or scanned; not symlinks.
    if [ ! -f "$f" ] || [ -L "$f" ]; then continue; fi
    existing=1
    small "$f" && lintable+=("$f")
done

# Each check runs in the background, writing $tmp/<n>.out and <n>.rc; names[n]
# keeps the report in order.
names=()
# Seconds, with fractions where date has %N (BSD date prints a literal N).
now() {
    local t
    t="$(date +%s.%N 2>/dev/null)" || t=""
    case "$t" in '' | *[!0-9.]*) date +%s ;; *) echo "$t" ;; esac
}
check() {
    local n="${#names[@]}" name="$1"
    shift
    names+=("$name")
    (
        set +e
        start="$(now)"
        "$@" >"$tmp/$n.out" 2>&1
        echo "$?" >"$tmp/$n.rc"
        end="$(now)"
        echo "$start $end" >"$tmp/$n.time"
    ) &
}

# Prints file $1 (a failed listing's errors) and fails, as that check.
listing_failed() {
    cat -- "$1"
    return 1
}
# Sets files to the files of kind $1 to lint: the changed ones, or every
# tracked one too when that kind's settings changed (or mise.toml), leaving
# out files over 1 MB. The listing goes through a temp file, so a failing
# scripts/lint-files.sh is reported as a failed check, not taken as no files.
files=()
kind_files() {
    local f list="$tmp/files-$1" err="$tmp/files-$1.err"
    files=()
    case "$all_kinds" in
        *" $1 "*) ;;
        *) [ "${#lintable[@]}" -gt 0 ] || return 0 ;;
    esac
    local ok=1
    : >"$list"
    : >"$err"
    case "$all_kinds" in
        *" $1 "*) scripts/lint-files.sh "$1" >>"$list" 2>>"$err" || ok=0 ;;
    esac
    if [ "${#lintable[@]}" -gt 0 ]; then
        scripts/lint-files.sh "$1" "${lintable[@]}" >>"$list" 2>>"$err" || ok=0
    fi
    if [ "$ok" = 0 ]; then
        check "scripts/lint-files.sh $1" listing_failed "$err"
        return 0
    fi
    if ! sort -zu "$list" >"$list.sorted" 2>>"$err"; then
        check "scripts/lint-files.sh $1" listing_failed "$err"
        return 0
    fi
    while IFS= read -r -d '' f; do
        if small "$f"; then files+=("$f"); fi
    done <"$list.sorted"
}
shell=() markdown=() yaml=() workflow=() dockerfile=()
if [ -x scripts/lint-files.sh ]; then
    kind_files shell && shell=(${files[@]+"${files[@]}"})
    kind_files markdown && markdown=(${files[@]+"${files[@]}"})
    kind_files yaml && yaml=(${files[@]+"${files[@]}"})
    kind_files workflow && workflow=(${files[@]+"${files[@]}"})
    kind_files dockerfile && dockerfile=(${files[@]+"${files[@]}"})
elif [ "${#lintable[@]}" -gt 0 ]; then
    note "scripts/lint-files.sh not found; skipped the linters"
fi

bash_syntax() {
    local f rc=0
    for f in "$@"; do bash -n -- "$f" || rc=1; done
    return "$rc"
}
# yamlfmt -lint, with a unified diff of each file it would change, as
# scripts/lint.sh does.
yaml_format() {
    local f
    if "$yamlfmt" -lint -quiet -- "$@"; then return 0; fi
    for f in "$@"; do
        "$yamlfmt" -in <"$f" | diff -u --label "$f" --label "$f (yamlfmt)" -- "$f" - || true
    done
    return 1
}

# The repo's config and .gitleaksignore, also for the temp dir scan below.
leak_opts=(--redact --no-banner --verbose --no-color --log-level warn
    --max-target-megabytes 1 --gitleaks-ignore-path "$repo")
if [ -f .gitleaks.toml ]; then leak_opts+=(--config "$repo/.gitleaks.toml"); fi
# Untracked files: gitleaks git doesn't see them, so they're copied to a temp
# dir under their repo paths and scanned from there, so findings and their
# fingerprints (as .gitleaksignore matches them) show the repo paths.
untracked_secrets() { cd "$tmp/untracked" && "$gitleaks" dir "${leak_opts[@]}" .; }

shellcheck="$(tool_path shellcheck)" || shellcheck=""
if [ "${#shell[@]}" -gt 0 ]; then
    check "bash -n" bash_syntax "${shell[@]}"
    if [ -n "$shellcheck" ]; then
        check "ShellCheck" "$shellcheck" --severity=warning -- "${shell[@]}"
    else
        note "$(why_missing shellcheck); skipped ShellCheck"
    fi
    if shfmt="$(tool_path shfmt)"; then
        check "shfmt -d" "$shfmt" -d -- "${shell[@]}"
    else
        note "$(why_missing shfmt); skipped shfmt"
    fi
fi
if [ "${#markdown[@]}" -gt 0 ]; then
    if rumdl="$(tool_path rumdl)"; then
        check "rumdl check" "$rumdl" check --no-cache -- "${markdown[@]}"
        check "rumdl fmt --check" "$rumdl" fmt --check --diff --no-cache -- "${markdown[@]}"
    else
        note "$(why_missing rumdl); skipped the Markdown checks"
    fi
fi
if [ "${#yaml[@]}" -gt 0 ]; then
    if yamlfmt="$(tool_path yamlfmt)"; then
        check "yamlfmt -lint" yaml_format "${yaml[@]}"
    else
        note "$(why_missing yamlfmt); skipped yamlfmt"
    fi
    if ryl="$(tool_path ryl)"; then
        check "ryl" "$ryl" check --no-cache -- "${yaml[@]}"
    else
        note "$(why_missing ryl); skipped ryl"
    fi
fi
if [ "${#workflow[@]}" -gt 0 ]; then
    if actionlint="$(tool_path actionlint)"; then
        # The pinned ShellCheck for run: blocks (none if it's missing, rather
        # than a mise shim that may fail); no pyflakes.
        if [ -z "$shellcheck" ]; then
            note "$(why_missing shellcheck); actionlint skipped ShellCheck on the workflows' run: blocks"
        fi
        check "actionlint" "$actionlint" -shellcheck="$shellcheck" -pyflakes= -- "${workflow[@]}"
    else
        note "$(why_missing actionlint); skipped actionlint"
    fi
fi
if [ "${#dockerfile[@]}" -gt 0 ]; then
    if hadolint="$(tool_path hadolint)"; then
        check "hadolint" "$hadolint" -- "${dockerfile[@]}"
    else
        note "$(why_missing hadolint); skipped hadolint"
    fi
fi
if [ "$run_ref_tests" = 1 ]; then
    check "scripts/test-check-skill-refs.sh" scripts/test-check-skill-refs.sh
fi
if [ "$run_refs" = 1 ]; then
    check "scripts/check-skill-refs.sh" scripts/check-skill-refs.sh
fi
if [ "$run_mise" = 1 ]; then
    case "$mise_state" in
        ok) check "mise lock --check" mise lock --check ;;
        untrusted) note "mise config not trusted; run \`mise trust\`; skipped mise lock --check" ;;
        missing) note "mise not found; skipped mise lock --check" ;;
    esac
fi
# gitleaks over the changed content only, never the whole history; each part
# is its own check, so they run in parallel.
if [ "$existing" = 1 ] || [ "$base" != "$head" ]; then
    if gitleaks="$(tool_path gitleaks)"; then
        if ! git diff --quiet; then
            check "gitleaks (unstaged changes)" "$gitleaks" git --pre-commit "${leak_opts[@]}" .
        fi
        if ! git diff --cached --quiet; then
            check "gitleaks (staged changes)" "$gitleaks" git --pre-commit --staged "${leak_opts[@]}" .
        fi
        if [ "$base" != "$head" ]; then
            check "gitleaks (commits since $upstream)" "$gitleaks" git --log-opts="$base..HEAD" "${leak_opts[@]}" .
        fi
        untracked=0
        # The untracked files, as listed for the changed paths above.
        while IFS= read -r -d '' f; do
            if [ ! -f "$f" ] || [ -L "$f" ]; then continue; fi
            if ! small "$f"; then
                note "skipped the secret scan of $f (over 1 MB)"
                continue
            fi
            if ! { mkdir -p "$tmp/untracked/$(dirname -- "$f")" && cp -- "$f" "$tmp/untracked/$f"; }; then
                continue
            fi
            untracked=1
        done <"$tmp/untracked-list"
        if [ "$untracked" = 1 ]; then
            check "gitleaks (untracked files)" untracked_secrets
        fi
    else
        note "$(why_missing gitleaks); skipped the secret scan"
    fi
fi
wait

failed=0
report=""
n=0
while [ "$n" -lt "${#names[@]}" ]; do
    rc="$(cat "$tmp/$n.rc" 2>/dev/null || echo 1)"
    if [ "${STOP_CHECKS_VERBOSE:-}" = 1 ]; then
        read -r start end <"$tmp/$n.time" || true
        verbose "ran ${names[$n]}: exit $rc ($(awk -v s="$start" -v e="$end" 'BEGIN { printf "%.2fs", e - s }'))"
    fi
    if [ "$rc" != 0 ]; then
        failed=$((failed + 1))
        # Long output is cut; the agent can rerun the check for the rest.
        report+="== ${names[$n]} failed (exit $rc) =="$'\n'"$(head -n 150 "$tmp/$n.out" 2>/dev/null || true)"$'\n\n'
    fi
    n=$((n + 1))
done
if [ "$failed" -gt 0 ]; then
    printf 'stop-checks: %d check(s) failed on the changed files; fix them, or say why not:\n\n%s' "$failed" "$report"
    exit 2
fi
