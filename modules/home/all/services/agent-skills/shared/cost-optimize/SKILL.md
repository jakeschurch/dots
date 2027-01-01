---
name: cost-optimize
description: Reduce tokens, latency and user effort per verified outcome. Use for cost or context audits, long agent runs, repeated tool calls, stalled delivery, or choosing between expensive execution paths.
---

# Cost optimize

Preserve the user's goal, quality bar, permissions and required checks. Apply this quietly during delivery. For an audit, report the biggest avoidable cost, the evidence and the first change to test.

## Choose the next action

- Identify the next observable result that advances acceptance. Check whether it already exists for the right revision, inputs and environment.
- Compare plausible routes by time to that result, total work including likely retries, risk and user intervention. Prefer the smallest reversible action that resolves the biggest uncertainty. Skip the comparison when the answer is obvious.
- Before an expensive run, check the assumptions most likely to invalidate it. For example, compare a test checkout with the package's generated inputs before compiling. If deciding between two fixes, find a case where they predict different results.
- When progress stalls, name what the last action taught you. Repeat only if something changed, a transient failure merits a bounded retry, or a required check calls for it. Otherwise switch hypotheses, fix the cause or work on an independent dependency.

## Spend fewer turns

- Answer direct questions first. Use known context and one authoritative lookup for volatile facts. Ask only for a decision that changes the path and cannot be resolved from evidence or existing authority.
- Batch independent reads. Filter at the source. Keep large logs out of the conversation. Expand the first relevant failure and its context on demand.
- Prefer completion events and bounded waits. Respect requested update cadence and lease deadlines. Read changes since the last observation. During a wait, report meaningful changes once.
- Reuse the current owner. Delegate when allowed and independent work shortens the critical path or supplies required review. Give each worker the goal, constraints, exact inputs and expected evidence. Reconcile conflicting findings at the source.
- At handoff, retain the goal, decisions, verified revision and results, unresolved blockers, owners and next trigger. Link to durable evidence. Distinguish local, deployed and live results.

## Verify the savings

For explicit optimization work, use [usage accounting](references/usage.md) if measurements are available. Rank changes by expected savings and confidence. Start with repeated context, avoidable fan-out, wasted retries and redundant output. Keep stable prompt prefixes reusable. Batch independent API work when latency permits.

Change one significant lever at a time. Compare similar tasks on success, elapsed time, tool calls, model usage and human corrections. Count failures and retries. Revert a change that degrades correctness or shifts work to the user. Respect model preferences. Propose changes to models, reasoning effort or hard budgets only with a quality check and authority to change them. Keep the current approach when evidence favors it.
