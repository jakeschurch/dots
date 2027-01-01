---
name: spike-first
description: Prove an uncertain design or integration with a small working spike or MVP before investing in broad tests. Use when starting or delegating a feature, choosing between approaches, or unblocking work stuck in test preparation. Skip for routine edits with known behavior.
---

# Spike first

Ask what has to work for the approach to be worth pursuing. Pick one observable
result that would answer that question. Give delegated workers the same question
and the evidence to bring back.

Run the smallest safe end-to-end path now. Use one representative input, the
real components at the uncertain boundary, and existing tools. Cut unrelated
scope. Keep authorization, isolation, data integrity and cleanup intact. If
access is missing, name the blocked step and prove what you can independently.
State what a substitute leaves unproven.

For example, before comparing connection lifetimes under load, send one job
through admission, execution and publication. Read back its durable settlement.
If admission fails, investigate that refusal before building a load harness.

Report what actually happened. On failure, fix the first demonstrated blocker or
change approach, then rerun the smallest case that can show the difference. Stop
expanding fixtures, reviews or benchmarks that cannot resolve the uncertainty.

Once the path works, preserve the demonstrated behavior with focused regression
tests. Use formal verification when an invariant must hold across states or
interleavings. Then expand to relevant failure cases, integration and load, and
finish required checks and reviews before shipping. Keep the spike's evidence
separate from release qualification.
