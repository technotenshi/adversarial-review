#!/usr/bin/env bash
#
# Offline tests for adversarial_review.sh using stubbed claude/codex CLIs.
# No API calls. Covers loop control, agent-failure halting, the Codex command
# line, and status-block parsing. Does NOT cover real Claude/Codex behaviour.
#
# Usage: ./tests/stub_agents.sh
# Requires: bash, jq

set -u

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/ar-stub-test.XXXXXX")"
[[ -n "$WORK" && -d "$WORK" ]] || { echo "mktemp failed"; exit 1; }
trap 'rm -rf "$WORK"' EXIT

PASS=0
FAIL=0
check() {
    local name="$1"; shift
    if "$@" >/dev/null 2>&1; then
        echo "PASS  $name"; PASS=$((PASS + 1))
    else
        echo "FAIL  $name"; FAIL=$((FAIL + 1))
    fi
}

# --- Stub agent (installed as both `claude` and `codex`) --------------------
mkdir -p "$WORK/bin" "$WORK/target"
cat > "$WORK/bin/agent" <<'EOF'
#!/usr/bin/env bash
name=$(basename "$0"); in=$(cat)
echo "$name $*" >> "$STUB_LOG"
echo "stub diagnostics" >&2
[[ "$name" == codex  && "${STUB_CODEX_FAIL:-0}"  == 1 ]] && exit 1
[[ "$name" == claude && "${STUB_CLAUDE_FAIL:-0}" == 1 ]] && exit 1
phase=1
[[ "$in" == *"Phase 2: Cross-Review"* ]] && phase=2
[[ "$in" == *"Phase 3: Meta-Review"* ]] && phase=3
[[ "$in" == *"Phase 4: Synthesis"* ]] && phase=4
# STUB_NOBLOCK=<agent>:<phase>: exit 0 but reply with plain text, no status block
if [[ "${STUB_NOBLOCK:-}" == "$name:$phase" ]]; then echo "Sorry, I could not complete that."; exit 0; fi
if [[ "$in" == *"Phase 4: Synthesis"* ]]; then
    [[ "${STUB_PHASE4_FAIL:-0}" == 1 ]] && exit 1
    printf -- '---SYNTHESIS_STATUS---\nFILES_MODIFIED: 1\nEXIT_SIGNAL: true\nSUMMARY: done\n---END_SYNTHESIS_STATUS---\n'
elif [[ "$in" == *"Phase 3: Meta-Review"* ]]; then
    if [[ "$name" == codex ]]; then verdict=${STUB_CODEX_CONSENSUS:-YES}; else verdict=${STUB_CLAUDE_CONSENSUS:-YES}; fi
    printf -- '---META_REVIEW_STATUS---\nCONSENSUS_REACHED: %s\nSUMMARY: ok\n---END_META_REVIEW_STATUS---\n' "$verdict"
elif [[ "$in" == *"Phase 2: Cross-Review"* ]]; then
    printf -- '---CROSS_REVIEW_STATUS---\nAGREEMENT_LEVEL: FULL\nSUMMARY: ok\n---END_CROSS_REVIEW_STATUS---\n'
elif [[ "${STUB_CLEAN:-0}" == 1 ]]; then
    printf -- 'NO_ISSUES\n---REVIEW_STATUS---\nISSUES_FOUND: 0\nEXIT_SIGNAL: true\nSUMMARY: clean\n---END_REVIEW_STATUS---\n'
else
    printf -- '---REVIEW_STATUS---\nISSUES_FOUND: 2\nEXIT_SIGNAL: false\nSUMMARY: Found a "quoted" bug: with colon\n---END_REVIEW_STATUS---\n'
fi
EOF
chmod +x "$WORK/bin/agent"
ln -s agent "$WORK/bin/claude"
ln -s agent "$WORK/bin/codex"
echo 'print(1)' > "$WORK/target/a.py"

# Fresh copy of the tool per scenario so state files never leak between runs.
# Sets RC, STATUS, LOG and moves into the copy.
run_scenario() {
    local dir="$WORK/run_$1"; shift
    mkdir -p "$dir"
    cp -R "$REPO/adversarial_review.sh" "$REPO/lib" "$REPO/prompts" "$dir/"
    export STUB_LOG="$dir/stub.log"
    : > "$STUB_LOG"
    cd "$dir" || exit 1
    env "$@" PATH="$WORK/bin:$PATH" ./adversarial_review.sh -m 1 "$WORK/target" > run.out 2>&1
    RC=$?
    STATUS=$(jq -r .status tracking.json 2>/dev/null)
    export RC STATUS
}

# --- Scenario 1: full four-phase run ---------------------------------------
run_scenario full STUB_CLEAN=0
check "full run: exit 0"                     test "$RC" -eq 0
check "full run: status fixed (synthesis done)"  test "$STATUS" = fixed
check "full run: all phase artifacts exist"  test -f artifacts/iter1_1_claude_review.md -a -f artifacts/iter1_2_codex_on_claude.md -a -f artifacts/iter1_3_claude_meta.md -a -f artifacts/iter1_4_synthesis.md
check "parser: quoted summary is valid JSON" jq -e '.history[0].result | fromjson | .summary == "Found a \"quoted\" bug: with colon"' tracking.json
check "parser: counts are numbers"           jq -e '.history[0].result | fromjson | .issues_found == 2' tracking.json
check "parser: YES maps to true"             jq -e '.history[] | select(.phase=="phase_3") | .result | fromjson | .consensus_reached == true' tracking.json
check "codex: command line"                  grep -qx 'codex exec --sandbox read-only --skip-git-repo-check -' "$STUB_LOG"
check "codex: stderr kept out of artifact"   bash -c '! grep -q "stub diagnostics" artifacts/iter1_1_codex_review.md && grep -q "stub diagnostics" artifacts/iter1_1_codex_review.codex.log'

# --- Scenario 2: both agents clean in phase 1 -------------------------------
run_scenario clean STUB_CLEAN=1
check "clean run: status clean, no phase 2"  bash -c '[[ "$STATUS" == clean && ! -f artifacts/iter1_2_claude_on_codex.md ]]'

# --- Consensus: both reviewers' meta-reviews must say YES ------------------
run_scenario bothyes STUB_CLEAN=0
check "consensus: both YES -> disagreement 0"  bash -c '[[ "$(jq -r .consecutive_disagreement .circuit_breaker.json)" == 0 ]]'

run_scenario codexno STUB_CODEX_CONSENSUS=NO
check "consensus: Codex NO -> counted as disagreement" bash -c '[[ "$(jq -r .consecutive_disagreement .circuit_breaker.json)" == 1 ]]'

run_scenario claudeno STUB_CLAUDE_CONSENSUS=NO
check "consensus: Claude NO -> counted as disagreement" bash -c '[[ "$(jq -r .consecutive_disagreement .circuit_breaker.json)" == 1 ]]'

run_scenario partial STUB_CODEX_CONSENSUS=PARTIAL
check "consensus: PARTIAL is not consensus"    bash -c '[[ "$(jq -r .consecutive_disagreement .circuit_breaker.json)" == 1 ]]'

# --- Scenarios 3-5: agent failures halt the loop ----------------------------
run_scenario codexfail STUB_CODEX_FAIL=1
check "codex fails: exit 1"                  test "$RC" -eq 1
check "codex fails: status agent_failed"     test "$STATUS" = agent_failed
check "codex fails: phase 2 never starts"    test ! -f artifacts/iter1_2_claude_on_codex.md

run_scenario claudefail STUB_CLAUDE_FAIL=1
check "claude fails: exit 1, agent_failed"   bash -c '[[ "$RC" -eq 1 && "$STATUS" == agent_failed ]]'

run_scenario noblock1 STUB_NOBLOCK=codex:1
check "no status block, phase 1: halts"        bash -c '[[ "$RC" -eq 1 && "$STATUS" == agent_failed && ! -f artifacts/iter1_2_claude_on_codex.md ]]'
run_scenario noblock2 STUB_NOBLOCK=claude:2
check "no status block, phase 2: halts"        bash -c '[[ "$RC" -eq 1 && "$STATUS" == agent_failed && ! -f artifacts/iter1_3_claude_meta.md ]]'
run_scenario noblock3 STUB_NOBLOCK=codex:3
check "no status block, phase 3: halts"        bash -c '[[ "$RC" -eq 1 && "$STATUS" == agent_failed && ! -f artifacts/iter1_4_synthesis.md ]]'
run_scenario noblock4 STUB_NOBLOCK=claude:4
check "no status block, phase 4: halts"        bash -c '[[ "$RC" -eq 1 && "$STATUS" == agent_failed ]]'

run_scenario phase4fail STUB_PHASE4_FAIL=1
check "phase 4 fails: exit 1, agent_failed"  bash -c '[[ "$RC" -eq 1 && "$STATUS" == agent_failed ]]'

# --- Summary ----------------------------------------------------------------
echo
echo "$PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
