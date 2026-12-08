# Adversarial Review

A tool in which two AI reviewers independently examine a target project, challenge each other's conclusions, and one of them applies the agreed fixes.

## Language

**Finding**:
A defect a reviewer reports about the target project, with a file, location, severity and suggested fix.
_Avoid_: Issue, problem, bug report

**Issue**:
A work item in this repository's own tracker. A defect reported during a review is a **Finding**, not an Issue.
_Avoid_: Using "issue" for a reviewer's report

**Clean**:
The outcome of a review run in which both reviewers report no **Findings**.
_Avoid_: Done, passed

**Fixed**:
The outcome of a review run in which the synthesizer reports it has applied all agreed **Findings**, without a further review confirming it.
_Avoid_: Clean, resolved

**Consensus**:
The state in which both reviewers state, after reading each other's critique, that they agree on the set of **Findings** to fix.
_Avoid_: Agreement (when only one reviewer says so)

**Phase**:
One of the four steps of an **Iteration**: independent review, cross-review, meta-review, synthesis.
_Avoid_: Stage, round

**Iteration**:
One pass through all four **Phases** against the target project.
_Avoid_: Round, cycle, loop
