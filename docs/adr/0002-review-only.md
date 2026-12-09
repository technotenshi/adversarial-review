# 0002: Keep code review read only

The current workflow asks Claude to apply fixes in Phase 4. We will keep all four Phases, with Phase 4 producing a report of Findings and suggested fixes instead. No Phase may edit the target project, and the tool will not offer an option to apply fixes. We give up automatic repair so the tool can review code without needing write access to the target.

## Rollout

The first change will make all Phases read only with respect to the target and add a test that confirms the target stays unchanged. Reviewing changed code by default is the agreed direction for a later change. Any redesign of the debate workflow is TBD. This decision has not yet been implemented.
