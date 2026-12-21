#!/bin/bash
# Lints and format-checks every tracked file of each significant language, as
# CI's refs job does (.github/workflows/skills.yml), and fails if any check
# finds a problem. It never changes a file.
#   scripts/lint.sh            every check
#   scripts/lint.sh CHECK...   only those checks, of:
#   • shellcheck: ShellCheck --severity=warning on the shell scripts;
#   • shfmt: shfmt -d on the shell scripts (settings in .editorconfig);
#   • markdown: rumdl check and rumdl fmt --check (.rumdl.toml);
#   • yaml: yamlfmt -lint (.yamlfmt) and ryl (.ryl.toml);
#   • actionlint: actionlint on the workflows (it runs ShellCheck on their
#     run: blocks too);
#   • hadolint: hadolint on the Dockerfiles (.hadolint.yaml).
# scripts/lint-files.sh picks each check's files, as the Stop hook's does.
# The tools are the versions mise.toml pins, on PATH: run `mise install`
# (mise's shims put them on PATH). The Stop hook
# (.claude/hooks/stop-checks.sh) runs the same checks on the changed files.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

all=(shellcheck shfmt markdown yaml actionlint hadolint)
checks=("$@")
[ "${#checks[@]}" -gt 0 ] || checks=("${all[@]}")

failed=()
# Runs check $1 as the command after it, noting a failure.
run() {
    local name="$1"
    shift
    echo "== $name"
    if ! "$@"; then failed+=("$name"); fi
}
# yamlfmt -lint on files $@; when it fails, a unified diff of each file that
# yamlfmt would change (its own -lint output puts whole files side by side).
yaml_format() {
    local f
    if yamlfmt -lint -quiet -- "$@"; then return 0; fi
    for f in "$@"; do
        yamlfmt -in <"$f" | diff -u --label "$f" --label "$f (yamlfmt)" -- "$f" - || true
    done
    return 1
}
# Sets files to the tracked files of kind $1. The list goes through a temp
# file, so a failing scripts/lint-files.sh stops the run instead of passing
# as no files.
files=()
listed="$(mktemp)"
trap 'rm -f "$listed"' EXIT
list() {
    files=()
    if ! scripts/lint-files.sh "$1" >"$listed"; then
        echo "lint.sh: scripts/lint-files.sh $1 failed" >&2
        exit 2
    fi
    while IFS= read -r -d '' f; do files+=("$f"); done <"$listed"
}
# True, after saying so, when the last list found no files: the check is
# skipped (an empty "${files[@]}" also trips set -u on bash 3.2).
none() {
    [ "${#files[@]}" -eq 0 ] || return 1
    echo "== $1: no files"
}

for check in "${checks[@]}"; do
    case "$check" in
        shellcheck)
            list shell
            none ShellCheck && continue
            run ShellCheck shellcheck --severity=warning -- "${files[@]}"
            ;;
        shfmt)
            list shell
            none shfmt && continue
            run shfmt shfmt -d -- "${files[@]}"
            ;;
        markdown)
            list markdown
            none Markdown && continue
            run "rumdl check" rumdl check --no-cache -- "${files[@]}"
            run "rumdl fmt --check" rumdl fmt --check --diff --no-cache -- "${files[@]}"
            ;;
        yaml)
            list yaml
            none YAML && continue
            run "yamlfmt -lint" yaml_format "${files[@]}"
            if command -v ryl >/dev/null 2>&1; then
                run ryl ryl check --no-cache -- "${files[@]}"
            else
                # Fails rather than skips, so CI can't pass without it.
                echo "== ryl"
                if [ "$(uname -sm)" = "Darwin x86_64" ]; then
                    # mise.toml pins ryl for linux and macos/arm64 only.
                    echo "lint.sh: ryl isn't available for this platform (no Intel macOS build; see mise.toml)" >&2
                else
                    echo "lint.sh: ryl not found; run \`mise install\`" >&2
                fi
                failed+=(ryl)
            fi
            ;;
        actionlint)
            list workflow
            none actionlint && continue
            run actionlint actionlint -- "${files[@]}"
            ;;
        hadolint)
            list dockerfile
            none hadolint && continue
            run hadolint hadolint -- "${files[@]}"
            ;;
        *)
            echo "lint.sh: unknown check $check (one of: ${all[*]})" >&2
            exit 2
            ;;
    esac
done

if [ "${#failed[@]}" -gt 0 ]; then
    echo "lint.sh: failed: ${failed[*]}" >&2
    exit 1
fi
echo "lint.sh: all checks passed"
