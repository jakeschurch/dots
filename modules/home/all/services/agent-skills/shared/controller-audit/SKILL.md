---
name: controller-audit
description: Audit a Kubernetes operator / kubebuilder / controller-runtime codebase (reconcilers, mappers, predicates, caches, CRDs, RBAC, CSI handlers, envtest) against a controller design standard, with per-finding failure scenarios and adversarial verification. Use when asked to "audit controllers", "controller audit", "operator audit", "review reconcilers", or check a repo against controller best practices. Read-only; produces an audit doc and optional issues.
---

# Controller / operator audit

Read-only audit of every controller in a repo. Output: one audit doc with
verified findings, a ranked fix list and a per-reconciler scorecard. Fix
nothing unless the user asks.

## Standard to audit against

1. If the repo has its own standard (`docs/controller-design-standard.md` or
   similar), use it. It wins over the bundled one.
2. Otherwise use `references/controller-design-standard.md` (rules + review
   checklist). `references/kubebuilder-best-practices.md` is the long form with
   rationale; read the sections you cite.
3. Note the controller-runtime and Kubernetes versions from `go.mod`; flag
   deprecated APIs for that version (e.g. `Requeue: true`).

## Severity

- **HIGH:** can wedge a resource forever, lose or double-apply work, orphan
  external state, block deletion/finalizers, or break a release/merge path.
- **MED:** hot loop, conflict storm, stale cache read with user-visible effect,
  unbounded status/memory growth, informer sprawl, missing leader gating.
- **LOW:** hygiene and drift from the standard with no concrete failure.

Every finding needs: `file:line`, the quoted code, the rule broken, and a
concrete **failure scenario** (inputs/state → wrong outcome). No scenario, no
finding.

## Phases

Use subagents if available (parallel per reconciler; a stronger model for
verification than for the first pass). Without subagents, do the phases
sequentially yourself, one reconciler at a time.

### 0. Inventory

Build a table, one row per reconciler:
- Kind, file, line count, `SetupWithManager` (For/Owns/Watches, predicates,
  mapper funcs, `MaxConcurrentReconciles`);
- which manager it runs on, that manager's cache config
  (`Cache.DefaultNamespaces`/`ByObject`, transforms), leader election;
- finalizers it adds, children it creates, external systems it calls;
- CRD source (markers vs hand YAML), status subresource, conditions type;
- RBAC source (`+kubebuilder:rbac` markers vs hand-written roles);
- envtest / fake-client test files covering it.

Quick pattern counts (non-test Go) to steer attention, e.g. with rg:
`Requeue:\s*true`, `RequeueAfter` near `return .*err`, `context\.Background\(\)`,
`\.Update\(ctx` vs `Patch(`, `Status\(\)\.Update`, `MergeFromWithOptimisticLock`,
`SetStatusCondition`, `ObservedGeneration`, `\.List\(ctx` inside map funcs,
`time\.Sleep`, `\+kubebuilder:rbac`, `envtest`.

### 1. Per-reconciler review

For each reconciler, walk every rule and checklist item of the standard:
reconcile shape (level-triggered, idempotent, ownership/fencing right after
Get, write order, bounded waits, no unbounded per-key loops), return semantics,
watches/mappers/predicates, cache scope, status/conditions/write discipline,
ownership and cleanup, CRD and RBAC, operability (effective-config logging,
metrics cardinality). Read the callers and requeue paths, not just the diff of
one function.

### 2. Cross-cutting

- Manager/cache scoping, cluster-wide informers started by stray cached Gets.
- Leader-only work (GC sweeps, singletons, metrics aggregation) running on
  non-leader or per-node managers.
- RBAC vs actual API calls: missing verbs, excess verbs (cluster-wide exec,
  secret writes, `/status` never written).
- CRD schemas: status subresource, `listType=map` conditions,
  `observedGeneration`, `maxItems`, CEL immutability, scope vs use,
  `resource-policy: keep` / prune protection.
- Update-vs-Patch and status-write discipline across the codebase.
- `context.Background()` and unbounded waits in reconcile paths.
- Two writers on the same field/annotation (flapping).
- Test coverage of finalizer, status-subresource, conflict and delete paths.

### 3. Adversarial verification

For each HIGH/MED finding, two independent verifiers (one for LOW) try to
**refute** it: read predicates, requeue paths, callers, tests, and (if allowed)
live cluster state. Keep a finding only if a verifier cannot refute it. Mark
**CONFIRMED** (scenario traced end to end or observed live) or **PLAUSIBLE**
(traced but not observed). Drop the rest and list them as "refuted".

Live cluster checks are read-only: `kubectl get/describe/logs`, conflict and
requeue rates from metrics, status object sizes. Never mutate.

### 4. Synthesis

Write `docs/audits/controller-audit-<YYYY-MM-DD>.md` in the repo (in a
worktree/branch if the repo uses them; ask before committing to the default
branch):

1. Summary: counts by severity, the 3-5 most important findings in a sentence each.
2. Inventory table from phase 0.
3. Per-reconciler tables: rule, severity, verdict, `file:line`, scenario, fix.
4. Cross-cutting section.
5. **Fix first**: ranked list (wedges and data loss, then hot loops and
   conflict storms, then hygiene), each with a one-line fix and size.
6. Checklist scorecard: reconcilers × checklist items (pass / fail / n/a).
7. Refuted findings (one line each, why refuted).

If the repo uses an issue tracker the user named (e.g. beads `bd create`), file
one issue per CONFIRMED HIGH/MED finding with the scenario and fix, then push
the tracker if it needs it.

## Done

Audit doc written, every HIGH/MED finding verified or dropped, issues filed if
asked, no code changed. Report the summary, the fix-first list and where the
doc lives.
