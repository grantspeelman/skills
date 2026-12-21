#!/bin/bash
# Lists the files of one kind, NUL-separated, for the linters in
# scripts/lint.sh (CI) and .claude/hooks/stop-checks.sh, so both pick the
# same files:
#   scripts/lint-files.sh KIND            every tracked file of that kind
#   scripts/lint-files.sh KIND FILE...    the FILEs of that kind
# KIND is one of:
#   shell       *.sh, *.bash, or a #! line for bash, sh, dash or ksh (as
#               .sandbox/*/files/pager and git-credential-github have)
#   markdown    *.md
#   yaml        *.yml, *.yaml (workflows included)
#   workflow    .github/workflows/*.yml or *.yaml, also under a skill's
#               template/
#   dockerfile  Dockerfile, Dockerfile.*, *.dockerfile
# Only existing regular files are listed: not symlinks, and not deleted
# files. Run it from the repo root.
set -euo pipefail

usage() {
    echo "usage: scripts/lint-files.sh shell|markdown|yaml|workflow|dockerfile [FILE...]" >&2
    exit 2
}
[ "$#" -ge 1 ] || usage
kind="$1"
shift
case "$kind" in shell | markdown | yaml | workflow | dockerfile) ;; *) usage ;; esac

shebang='^#![[:space:]]*([^[:space:]]*/)?(env[[:space:]]+(-S[[:space:]]+)?)?(bash|sh|dash|ksh)([[:space:]]|$)'

# True when file $1 is of kind $kind.
is_kind() {
    local f="$1" first
    case "$kind" in
        shell)
            case "$f" in *.sh | *.bash) return 0 ;; esac
            first=""
            IFS= read -r first <"$f" 2>/dev/null || true
            [[ $first =~ $shebang ]]
            ;;
        markdown) case "$f" in *.md) return 0 ;; *) return 1 ;; esac ;;
        yaml) case "$f" in *.yml | *.yaml) return 0 ;; *) return 1 ;; esac ;;
        workflow)
            case "$f" in
                .github/workflows/*.yml | .github/workflows/*.yaml) return 0 ;;
                */.github/workflows/*.yml | */.github/workflows/*.yaml) return 0 ;;
                *) return 1 ;;
            esac
            ;;
        dockerfile)
            case "${f##*/}" in
                Dockerfile | Dockerfile.* | *.dockerfile) return 0 ;;
                *) return 1 ;;
            esac
            ;;
    esac
}

emit() {
    local f="$1"
    if [ ! -f "$f" ] || [ -L "$f" ]; then return 0; fi
    if is_kind "$f"; then printf '%s\0' "$f"; fi
}

if [ "$#" -gt 0 ]; then
    for f in "$@"; do emit "$f"; done
else
    # Through a temp file, so a failing git ls-files fails this script
    # instead of listing no files.
    tracked="$(mktemp)"
    trap 'rm -f "$tracked"' EXIT
    if ! git ls-files -z >"$tracked"; then
        echo "lint-files.sh: git ls-files failed" >&2
        exit 1
    fi
    while IFS= read -r -d '' f; do emit "$f"; done <"$tracked"
fi
