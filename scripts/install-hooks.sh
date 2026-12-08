#!/usr/bin/env bash
#
# One time setup per clone: enable the tracked git hooks and make the
# upstream remote (the original author's repo) refuse pushes.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

chmod +x .githooks/guard.sh .githooks/pre-commit .githooks/pre-merge-commit .githooks/pre-push
git config core.hooksPath .githooks
echo "core.hooksPath set to .githooks"

if git remote get-url upstream >/dev/null 2>&1; then
    # Replace every configured push URL, not just the first one.
    git config --unset-all remote.upstream.pushurl || true
    git config --add remote.upstream.pushurl no_push
    echo "upstream remote: pushes disabled"
fi

if ! command -v gitleaks >/dev/null 2>&1; then
    echo "WARNING: gitleaks not found; the pre-commit secrets scan will be skipped." >&2
fi
