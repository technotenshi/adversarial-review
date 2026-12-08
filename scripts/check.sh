#!/usr/bin/env bash
#
# Checks shared by the pre-push hook and CI: bash syntax of every script,
# then the offline stub tests. Needs bash and jq.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

echo "== bash -n =="
bash -n adversarial_review.sh lib/*.sh tests/*.sh scripts/*.sh \
    .githooks/guard.sh .githooks/pre-commit .githooks/pre-merge-commit .githooks/pre-push

echo "== tests/stub_agents.sh =="
./tests/stub_agents.sh
