#!/bin/bash
# Copy the sbx template into a target repo and fill in its name.
#   render.sh <target-repo> <project-slug>
# __PROJECT__ becomes the slug, in file contents and paths (the kit lives in
# .sandbox/<slug>/), and __PROJECT_REPO__ the repo's owner/name from its origin
# remote (the slug if there's no remote).
# Refuses to overwrite: if any file it would write already exists in the
# target, it lists them and exits 3 without writing anything. Leaves the other
# __PROJECT_*__ tailoring markers in place for the skill to fill in.
set -euo pipefail

if [ $# -ne 2 ]; then
    echo "Usage: $(basename "$0") <target-repo> <project-slug>" >&2
    exit 64
fi

TEMPLATE="$( cd "$( dirname "${BASH_SOURCE[0]}" )/../template" && pwd )"
target="$( cd "$1" && pwd )"
slug="$2"

# The slug names the sandbox and the kit, so it must be a valid sandbox name
# too: 2-63 characters, lowercase letters, digits and inner hyphens.
if ! [[ "$slug" =~ ^[a-z0-9][a-z0-9-]{0,61}[a-z0-9]$ ]]; then
    echo "Project slug must be 2-63 lowercase letters, digits or inner '-' (got '$slug')." >&2
    exit 64
fi
if [ "$slug" = default ]; then
    echo "'default' is reserved as a sandbox name; pick another slug." >&2
    exit 64
fi

repo="$(git -C "$target" remote get-url origin 2>/dev/null || true)"
repo="${repo%.git}"
repo="$(printf '%s' "$repo" | sed -E 's#^.*[:/]([^/:]+/[^/:]+)$#\1#')"
if ! [[ "$repo" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]]; then
    repo="$slug"
fi

mapfile -t files < <(cd "$TEMPLATE" && find . -type f | sed 's|^\./||' | sort)
dest() { printf '%s' "${1//__PROJECT__/$slug}"; }

conflicts=()
for f in "${files[@]}"; do
    [ -e "$target/$(dest "$f")" ] && conflicts+=("$(dest "$f")")
done
if [ ${#conflicts[@]} -gt 0 ]; then
    echo "These files already exist in $target; nothing was written:" >&2
    printf '  %s\n' "${conflicts[@]}" >&2
    exit 3
fi

for f in "${files[@]}"; do
    out="$target/$(dest "$f")"
    mkdir -p "$(dirname "$out")"
    sed -e "s|__PROJECT_REPO__|${repo}|g" -e "s|__PROJECT__|${slug}|g" "$TEMPLATE/$f" > "$out"
    [ -x "$TEMPLATE/$f" ] && chmod +x "$out"
    dest "$f"; echo
done
