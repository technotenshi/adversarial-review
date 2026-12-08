# AGENTS.md

This file provides guidance to coding agents (Claude Code, Codex, and others) when working with this repository. It is the canonical instructions file; CLAUDE.md only references it.

Adversarial Review is a bash tool (no build step) where Claude and GPT Codex independently review a target project, cross-review each other's findings, debate via meta-review, then Claude synthesizes and implements fixes. Based on [asimov-ralph](https://github.com/frankbria/ralph-claude-code). Status: prototype; a real Claude + Codex end-to-end run has not been verified.

## Branch rules

No commits and no pushes to `main` or `master`, by anyone. Every change goes on a branch and lands through a pull request (decision: `docs/adr/0001-no-direct-changes-to-main.md`).

- Run `./scripts/install-hooks.sh` once per clone. It enables the tracked hooks in `.githooks/` (pre-commit, pre-merge-commit, pre-push) and disables pushes to the `upstream` remote.
- Hooks refuse commits and merge commits while on main or master, and refuse any push that updates or deletes them, including `git push origin feature:main`. pre-commit also runs gitleaks on staged changes; pre-push runs `scripts/check.sh`.
- A GitHub ruleset enforces the same rule on the server: pull request required, conversations resolved, signed commits, linear history, no force push, no deletion, no bypass. CI (`check` job) must pass.
- Agents never use `--no-verify`, edit or disable the hooks, or change the ruleset or other repo settings unless the owner asks. The owner merges pull requests; agents do not.
- Keeping local main current is allowed only as `git pull --ff-only`.
- Check `git branch --show-current` before committing; if it prints main, create a branch first.
- Report security issues through `SECURITY.md`, not a public Issue.

## Commands

```bash
./scripts/install-hooks.sh                            # Once per clone: enable hooks, disable upstream pushes
./scripts/check.sh                                    # bash -n plus stub tests (same as pre-push and CI)
./adversarial_review.sh ../my-project                 # Real run (spends API calls, up to 7 per iteration)
./adversarial_review.sh -m 5 -v -t 15 ../my-project   # 5 iters, verbose, 15m per-agent timeout
./adversarial_review.sh --dry-run ../my-project       # No agent calls
./adversarial_review.sh --status | --circuit-status   # Inspect state
./adversarial_review.sh --reset | --reset-circuit     # Clear state
./tests/stub_agents.sh                                # Offline tests, stubbed claude/codex; needs bash + jq
bash -n adversarial_review.sh lib/*.sh tests/*.sh     # Syntax check
shellcheck -S warning adversarial_review.sh lib/*.sh tests/*.sh   # Lint; existing SC2155 warnings in the main script and lib/
```

Dependencies: `claude` (`npm install -g @anthropic-ai/claude-code`), `codex` (`npm install -g @openai/codex`), `jq`, and `gtimeout` from coreutils on macOS (`timeout` on Linux). The script's install hints say `brew`; use your own package manager. Without a timeout command it warns and runs agents unbounded.

## Architecture

`adversarial_review.sh` (~860 lines) loops up to `-m` iterations (default 3):

1. **Phase 1: Independent Reviews** - Claude and Codex review code in parallel (both clean = stop)
2. **Phase 2: Cross-Review** - Each reviews the other's findings
3. **Phase 3: Meta-Review** - Each responds to feedback on their review
4. **Phase 4: Synthesis** - Claude synthesizes findings and edits the target (`--dangerously-skip-permissions`)

End statuses in `tracking.json`: `clean` (both reviewers found nothing), `fixed` (synthesis finished, not re-reviewed), `agent_failed` (agent failure, timeout, or exit 0 with no valid status block, via `wait_for_agents` and `require_status_block`; phases 1 and 4 return 2, phases 2 and 3 return 1), `circuit_open`, `max_iterations`. Consensus means both meta-reviews say `YES`. Terms are defined in `GLOSSARY.md`; use **Finding** for a reviewer's report and **Issue** only for tracker issues.

- `lib/circuit_breaker.sh` - opens on no progress (3 iterations), persistent disagreement (5), same issues repeated (3); override with `CB_NO_PROGRESS_THRESHOLD`, `CB_DISAGREEMENT_THRESHOLD`, `CB_SAME_ISSUES_THRESHOLD`.
- `lib/response_analyzer.sh` - keyword/hash analysis of outputs; its functions are not currently called by the main script.
- `lib/date_utils.sh` - ISO timestamps, epoch seconds, durations.
- `prompts/` - one template per phase: `initial_review.md`, `cross_review.md`, `meta_review.md`, `synthesis.md`.

Prompts end with a status block that `parse_status_block` turns into JSON (`YES`/`FULL` become true, `NO`/`LOW` false):
```
---REVIEW_STATUS---
ISSUES_FOUND: 3
EXIT_SIGNAL: false
SUMMARY: Found critical issues
---END_REVIEW_STATUS---
```
Block names: `REVIEW_STATUS`, `CROSS_REVIEW_STATUS`, `META_REVIEW_STATUS`, `SYNTHESIS_STATUS`. Renaming a field in a prompt means checking the parser and tests.

## State and artifacts

State lives in the tool's own directory (not the target), is gitignored, and is shared across targets; run `--reset` between targets.

- `tracking.json` (iteration, status, history), `.circuit_breaker.json`, `.circuit_breaker_history.json`, `.response_analysis.json`
- `artifacts/iter{N}_{phase}_{agent}_{type}.md`, e.g. `iter1_1_claude_review.md`, `iter1_2_codex_on_claude.md`, `iter1_3_claude_meta.md`, `iter1_4_synthesis.md`
- `artifacts/*.codex.log` - Codex stderr, kept out of the review artifact

## Conventions

- Scripts use `set -euo pipefail`, 4-space indent, `local` variables, `log_info`/`log_error` style helpers, and `export -f` for functions in `lib/`.
- Codex runs as `codex exec --sandbox read-only --skip-git-repo-check -` with the prompt on stdin (checked against codex 0.174.0; re-check after upgrades). Only Phase 4 Claude may edit the target.
- Build JSON with `jq --arg`, never string concatenation (quotes in agent output broke it).
- Commits: short imperative subject (`Fix ...`, `Add ...`); changes go on a branch and PR, never on main (see Branch rules).

## Pitfalls

- `((iteration++))` returns 1 from 0 and trips `set -e`; use `((iteration++)) || true`.
- macOS: no `head -z`, no `timeout`, and system bash is 3.2 (no associative arrays or `mapfile`).
- Background agents (`&`) must not block on stdin.
- `-p FILE` copies the file over the tracked `prompts/initial_review.md`; check `git status` afterwards.
- Phase 1 only collects `.py`, `.ts/.tsx/.js/.jsx` and `.sh` files, and `initial_review.md` has Python/PyTorch-specific checks.
- Phase 4 edits the target with permissions skipped: only run it on a project under version control.

## Extending

- **New agent (e.g. Gemini):** add `run_gemini()` like `run_claude()`/`run_codex()`, run it in parallel in each phase via `wait_for_agents`, make cross-review 3-way, and have synthesis weigh all three.
- **Review criteria:** edit `prompts/initial_review.md` (checks, severities, output format).
- **Tests:** add a scenario to `tests/stub_agents.sh`; it copies the tool to a temp dir per scenario, so state never leaks.

## Known Issues / TODOs

1. No real-CLI test and no bats tests; `./tests/stub_agents.sh` is stub-only
2. No cost tracking
3. Same-issue detection hashes raw review text, which differs on every LLM run, so it rarely fires; `response_analyzer.sh` has an unused normalized hash
4. `LOGS_DIR` is created but nothing writes to it

## Agent skills

### Issue tracker

GitHub Issues on the fork technotenshi/adversarial-review via `gh` (never the upstream alecnielsen/adversarial-review). See `docs/agents/issue-tracker.md`.

### Triage labels

Default five-role vocabulary (needs-triage, needs-info, ready-for-agent, ready-for-human, wontfix). See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `GLOSSARY.md` + `docs/adr/` at the repo root. See `docs/agents/domain.md`.

## Related Projects

- [asimov-ralph](https://github.com/frankbria/ralph-claude-code) - The autonomous dev loop this is based on
- [D3 Framework](https://arxiv.org/abs/2410.04663) - Academic research on adversarial AI debate
- [ChatEval](https://github.com/thunlp/ChatEval) - Multi-agent debate for evaluation
