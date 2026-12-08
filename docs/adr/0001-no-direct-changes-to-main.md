# 0001: No direct commits or pushes to main

Status: accepted, 2026-12-08

## Context

The repository is public. Coding agents work in it with broad permissions, and one of them (Phase 4 synthesis) edits other projects with permissions skipped. A mistaken or malicious change that lands on main would reach every clone and every agent that trusts it.

## Decision

Nothing is committed or pushed to `main` or `master` directly, by anyone. All changes land through a pull request.

- Local guardrail: tracked git hooks in `.githooks/` (pre-commit, pre-merge-commit, pre-push), enabled per clone by `scripts/install-hooks.sh`. They stop honest mistakes and agents that follow the rules.
- Server side enforcement: a GitHub ruleset on the default branch requires a pull request, resolved conversations and linear history, and blocks force pushes and deletion. It has no bypass actors. The `check` job of `.github/workflows/ci.yml` is added as a required status check once it has run.
- Agents never use `--no-verify`, edit the hooks, or change the ruleset unless the owner asks.

## Considered options

- Hooks only. Rejected as the sole control: `--no-verify` and a fresh clone without the installer skip them.
- A ruleset with a bypass for the repository admin. Not chosen. It would let the owner push straight to main, which is the behavior this decision removes. It does allow a faster emergency path than the option chosen.
- Requiring one approving review. Not chosen: the repository has one maintainer, and GitHub does not let an author approve their own pull request, so the rule would block every merge.

## Consequences

- In an emergency the admin has to edit the ruleset first, then change it back. That costs a few minutes and is accepted.
- Every change, including documentation, needs a branch and a pull request.
- The hooks protect only clones where the installer has run; the ruleset covers the rest.
- Without a required review, the pull request step is a checkpoint for the owner, not a second reviewer.
- Signed commits are not required. GitHub blocks a squash merge when the pull request branch holds unsigned commits, and commit signing is not set up on the owner's machine. Requiring signatures can be added later with SSH signing.
