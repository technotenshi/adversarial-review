#!/usr/bin/env bash
#
# Checks shared by the pre-push hook and CI: bash syntax and shellcheck of every
# script, then the offline stub tests. Needs bash and jq; shellcheck is required
# in CI and skipped with a warning elsewhere.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

SCRIPTS=(adversarial_review.sh lib/*.sh tests/*.sh scripts/*.sh .githooks/*)

echo "== bash -n =="
for f in "${SCRIPTS[@]}"; do bash -n "$f"; done

echo "== shellcheck =="
if command -v shellcheck >/dev/null 2>&1; then
    shellcheck -S warning "${SCRIPTS[@]}"
elif [[ -n "${CI:-}" ]]; then
    echo "shellcheck not found in CI" >&2
    exit 1
else
    echo "WARNING: shellcheck not found; skipping." >&2
fi

echo "== tests/stub_agents.sh =="
./tests/stub_agents.sh
