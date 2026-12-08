#!/usr/bin/env bash
#
# Shared guard for the git hooks. Refuses work that targets a protected branch.
#
#   guard.sh branch   refuse when HEAD is on a protected branch (commit, merge)
#   guard.sh push     read the pre-push ref list on stdin and refuse any update
#                     or deletion of a protected remote branch
#
# There is deliberately no override variable. See docs/adr/0001-no-direct-changes-to-main.md.

set -euo pipefail

PROTECTED_BRANCHES="main master"

is_protected() {
    local name="$1" b
    for b in $PROTECTED_BRANCHES; do
        [[ "$name" == "$b" ]] && return 0
    done
    return 1
}

refuse() {
    {
        echo "BLOCKED: $1"
        echo "Changes to main reach it through a pull request only."
        echo "Create a branch (git switch -c <name>), commit there, push it, and open a PR."
        echo "Rules: AGENTS.md, section Branch rules."
    } >&2
    exit 1
}

mode="${1:-}"
case "$mode" in
    branch)
        current="$(git symbolic-ref --short -q HEAD || true)"
        if [[ -n "$current" ]] && is_protected "$current"; then
            refuse "you are on '$current'; committing or merging here is not allowed."
        fi
        ;;
    push)
        while read -r _local_ref _local_sha remote_ref _remote_sha; do
            [[ -n "${remote_ref:-}" ]] || continue
            if is_protected "${remote_ref#refs/heads/}" && [[ "$remote_ref" == refs/heads/* ]]; then
                refuse "this push updates or deletes '$remote_ref'."
            fi
        done
        ;;
    *)
        echo "usage: guard.sh branch|push" >&2
        exit 2
        ;;
esac
