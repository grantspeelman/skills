#!/usr/bin/env bash
# Start (or create) this repo's Docker Sandbox and attach to the agent.
#
#   .sandbox/start.sh [--reset] [agent] [-- agent args...]
#
# agent defaults to claude. The sandbox is named gps-skills for claude and
# gps-skills-<agent> otherwise, so each agent gets its own.
#
# The first run creates the sandbox in clone mode with this repo's kits and
# published ports, then stores the GitHub token for that sandbox only. sbx
# runs a command that reads the token from the gh.env file below whenever it
# needs it, so the token never appears in argv, logs or the repo. Later runs
# attach, and say so if the kits under .sandbox/ changed since the sandbox
# was created. --reset recreates the sandbox, saving the agent's unpushed
# branches as local branches first.
#
# Runs on the host. It never changes host-wide sbx settings or policy.
#
# Environment:
#   SBX_GH_ENV       token file (default ~/.config/grantspeelman/skills/gh.env), with a
#                    GH_TOKEN=... line
#   SBX_GITHUB_KIT   yes|no: force adding .sandbox/gps-skills-github or not
#                    (default: no for agents whose own kit declares a github
#                    credential, yes otherwise)
#   HERDR_SOCKET_PATH  if set (running under herdr), sbx runs with
#                    HERDR_AGENT=<agent> so herdr can tell which agent it is
set -euo pipefail

slug=gps-skills
repo_id=grantspeelman/skills

# Ports dev servers listen on inside the sandbox, published to an
# OS-assigned port on the host's 127.0.0.1 (see .sandbox/README.md).
# This repo has no dev servers.
publish_ports=()

# Agents whose own kit already declares a github credential (checked
# 2026-11-26): adding .sandbox/gps-skills-github as well would make two.
own_github_agents=" copilot opencode docker-agent "

die() { echo "start.sh: $*" >&2; exit 1; }
say() { echo "start.sh: $*" >&2; }
interactive() { [ -t 0 ] && [ -t 1 ]; }
# yes/no question; default no, and no without a terminal.
confirm() {
    local a
    interactive || return 1
    printf 'start.sh: %s [y/N] ' "$1" >&2
    read -r a || return 1
    [ "$a" = y ] || [ "$a" = Y ]
}
sha256() { if command -v sha256sum >/dev/null 2>&1; then sha256sum; else shasum -a 256; fi; }
# Single-quote a string for the host shell sbx runs the token command in.
shquote() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }

reset=no
agent=claude
agent_set=no
agent_args=()
while [ $# -gt 0 ]; do
    case "$1" in
        --reset) reset=yes; shift ;;
        -h|--help) sed -n '2,26p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        --) shift; agent_args=("$@"); break ;;
        -*) die "unknown option $1 (try --help)" ;;
        *)
            [ "$agent_set" = no ] || die "one agent only (got '$agent' and '$1')"
            agent="$1"; agent_set=yes; shift ;;
    esac
done
case "$agent" in
    ''|-*|*[!A-Za-z0-9-]*) die "agent name must be letters, digits and '-' (got '$agent')" ;;
esac

if [ "$agent" = claude ]; then name="$slug"; else name="$slug-$agent"; fi
[ ${#name} -le 63 ] || die "sandbox name $name is longer than 63 characters"

command -v sbx >/dev/null 2>&1 || die "sbx isn't on PATH; see .sandbox/README.md to install it"
root="$(git rev-parse --show-toplevel 2>/dev/null)" || die "run this from inside the repo"
cd "$root"

kit=".sandbox/$slug"
ghkit=".sandbox/$slug-github"
[ -f "$kit/$slug.yaml" ] || die "no kit at $kit"

case "${SBX_GITHUB_KIT:-}" in
    yes) use_ghkit=yes ;;
    no) use_ghkit=no ;;
    '') case "$own_github_agents" in *" $agent "*) use_ghkit=no ;; *) use_ghkit=yes ;; esac ;;
    *) die "SBX_GITHUB_KIT must be yes or no" ;;
esac
if [ "$use_ghkit" = yes ] && [ ! -f "$ghkit/$slug-github.yaml" ]; then
    die "no kit at $ghkit"
fi

gh_env="${SBX_GH_ENV:-$HOME/.config/$repo_id/gh.env}"
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/sbx-start/$repo_id"
hash_file="$state_dir/$name.kit-hash"

# Hash of every file in the kit dirs sbx builds from (working tree, so an
# uncommitted edit counts too).
kit_hash() {
    local dirs=("$kit")
    [ "$use_ghkit" = yes ] && dirs+=("$ghkit")
    find "${dirs[@]}" -type f | LC_ALL=C sort | while IFS= read -r f; do
        printf '%s\n' "$f"
        sha256 < "$f"
    done | sha256 | cut -d' ' -f1
}

exists() { sbx ls -q 2>/dev/null | grep -qx -- "$name"; }

check_token_file() {
    local how
    how="Create a fine-grained token at https://github.com/settings/personal-access-tokens/new
  for $repo_id only, with Contents: read and write, Pull requests: read and write,
  Metadata: read (always included), and nothing else. Then:
    mkdir -p \"$(dirname "$gh_env")\"
    printf 'GH_TOKEN=%s\\n' '<token>' > \"$gh_env\"   # or edit it with your editor
    chmod 600 \"$gh_env\""
    if [ ! -f "$gh_env" ]; then
        die "no token file at $gh_env.
$how"
    fi
    if ! grep -q '^GH_TOKEN=..*' "$gh_env"; then
        die "$gh_env has no GH_TOKEN=... line.
$how"
    fi
    if [ -n "$(find "$gh_env" -prune \( -perm -040 -o -perm -004 \) -print)" ]; then
        say "warning: $gh_env can be read by other users; chmod 600 \"$gh_env\""
    fi
}

create() {
    local args=(--name "$name" --clone --kit "./$kit")
    local p
    [ "$use_ghkit" = yes ] && args+=(--kit "./$ghkit")
    for p in ${publish_ports[@]+"${publish_ports[@]}"}; do args+=(--publish "$p"); done
    say "creating sandbox $name ($agent)"
    sbx create "${args[@]}" "$agent" "$root"
    mkdir -p "$state_dir"
    kit_hash > "$hash_file"
    # The command, not the token, is stored; sbx runs it on the host when it
    # needs the token (verified now, cached 55 minutes by default).
    if ! sbx secret set github --sandbox "$name" \
            --command "sed -n 's/^GH_TOKEN=//p' $(shquote "$gh_env")"; then
        die "sandbox created, but storing the token failed. Retry:
  sbx secret set github --sandbox $name --command \"sed -n 's/^GH_TOKEN=//p' $(shquote "$gh_env")\""
    fi
}

# Before removing the sandbox: keep the agent's work. `sbx rm` removes the
# sandbox-<name> remote and with it the remote-tracking branches a fetch
# leaves, so branches with commits that aren't on origin are saved as local
# branches sbx/<name>/<branch>. Uncommitted changes in the sandbox can't be
# saved this way; they're listed and need a yes.
save_work() {
    local remote="sandbox-$name" ref branch keep dirty
    sbx exec "$name" true >/dev/null || die "couldn't start $name to save its work; not removing it"
    git fetch -q "$remote" || die "git fetch $remote failed; not removing $name"
    # shellcheck disable=SC2016 # $WORKSPACE_DIR expands inside the sandbox
    if ! dirty="$(sbx exec "$name" sh -c 'cd "$WORKSPACE_DIR" && git status --porcelain' 2>/dev/null)"; then
        dirty="(couldn't check $name for uncommitted changes)"
    fi
    for ref in $(git for-each-ref --format='%(refname)' "refs/remotes/$remote/"); do
        branch="${ref#refs/remotes/"$remote"/}"
        [ "$branch" = HEAD ] && continue
        [ -n "$(git rev-list -n1 "$ref" --not --remotes=origin 2>/dev/null)" ] || continue
        keep="sbx/$name/$branch"
        if git show-ref -q --verify "refs/heads/$keep"; then
            if [ "$(git rev-parse "refs/heads/$keep")" != "$(git rev-parse "$ref")" ]; then
                die "local branch $keep already exists and differs from $ref; rename or delete it first"
            fi
        else
            git branch -q "$keep" "$ref"
        fi
        say "saved $branch as local branch $keep"
    done
    if [ -n "$dirty" ]; then
        say "uncommitted changes in $name will be lost (commit them inside first to keep them):"
        printf '%s\n' "$dirty" >&2
        confirm "Remove $name anyway?" || die "not removing $name"
    fi
}

if [ "$reset" = no ] && exists && [ -f "$hash_file" ] && [ "$(kit_hash)" != "$(cat "$hash_file")" ]; then
    say "the kits under .sandbox/ changed since $name was created; it still runs the old ones"
    if confirm "Recreate $name with the new kits (saves its unpushed branches first)?"; then
        reset=yes
    elif ! interactive; then
        say "no terminal to ask on; carrying on with the old kits (.sandbox/start.sh --reset recreates)"
    fi
elif exists && [ ! -f "$hash_file" ]; then
    say "no record of the kits $name was created with; recording the current ones"
    mkdir -p "$state_dir"
    kit_hash > "$hash_file"
fi

if [ "$reset" = yes ] && exists; then
    check_token_file
    interactive || die "--reset needs a terminal (sbx rm asks to confirm)"
    save_work
    sbx rm "$name" || die "$name not removed"
    exists && die "$name still exists; not recreating"
    rm -f "$hash_file"
fi

if ! exists; then
    check_token_file
    create
fi

run=(sbx run --name "$name")
[ ${#agent_args[@]} -gt 0 ] && run+=(-- "${agent_args[@]}")
if [ -n "${HERDR_SOCKET_PATH:-}" ]; then
    exec env HERDR_AGENT="$agent" "${run[@]}"
fi
exec "${run[@]}"
