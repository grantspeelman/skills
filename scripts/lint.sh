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
# Sets files to the tracked files of kind $1.
files=()
list() {
    files=()
    while IFS= read -r -d '' f; do files+=("$f"); done < <(scripts/lint-files.sh "$1")
}

for check in "${checks[@]}"; do
    case "$check" in
        shellcheck)
            list shell
            run ShellCheck shellcheck --severity=warning -- "${files[@]}"
            ;;
        shfmt)
            list shell
            run shfmt shfmt -d -- "${files[@]}"
            ;;
        markdown)
            list markdown
            run "rumdl check" rumdl check --no-cache -- "${files[@]}"
            run "rumdl fmt --check" rumdl fmt --check --diff --no-cache -- "${files[@]}"
            ;;
        yaml)
            list yaml
            run "yamlfmt -lint" yaml_format "${files[@]}"
            run ryl ryl check --no-cache -- "${files[@]}"
            ;;
        actionlint)
            list workflow
            run actionlint actionlint -- "${files[@]}"
            ;;
        hadolint)
            list dockerfile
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
