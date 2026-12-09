---
name: review-crucible
description: Evidence-adjudicated multi-model code review. Use when the user asks for review-crucible, a crucible review, or parallel review with independent parent validation. Fresh Claude and Codex reviewers explore correctness, contracts and repository conventions; the parent personally verifies every candidate and delivers ranked, substantiated findings for drill-down. Review-only; not an autofix loop or aggregation of reviewer opinions.
---
# Review Crucible

Independent perspectives generate hypotheses. The parent tests those hypotheses against the code. Only substantiated findings reach the ranked issue list.

## When to Use

Use for a PR, committed range, or working-tree review when the user wants multi-agent exploration followed by skeptical validation and interactive drill-down. An explicit invocation requests this multi-agent workflow; do not launch it merely because a task is complex. Creating or discussing this skill does not request a review run.

This skill owns orchestration and acceptance. Other review skills provide focused lenses, not competing orchestration or publication policies. Do not run an autofix/review loop unless separately requested.

## Procedure

### 1. Establish the review contract

- Resolve the explicit target first: repository/worktree, PR or range, intended behavior, related requirements, and exclusions. Ask only when a consequential scope decision cannot be inferred safely.
- **No-argument default:** use the current repository and branch. Look up its open PR (for GitHub, `gh pr view` plus PR metadata); use that PR's actual base branch and requirements. Review the committed current branch HEAD against its merge base with the PR base. Record the PR head separately and disclose any local/unpushed divergence; never claim the remote PR's exact revision was reviewed when it differs. If there is no open PR, compare committed HEAD against the merge base with the repository's remote default branch, not an assumed `main`. Default to committed branch changes only: disclose staged, unstaged, and untracked changes as excluded, unless the user requested working-tree review. Missing/ambiguous base refs, detached HEAD without a clear target, multiple plausible PRs, or unavailable PR lookup that prevents safe scope resolution require a focused question; do not interpret authentication/network failure as proof that no PR exists. Do not fetch, checkout, or mutate the worktree merely to guess a target; request clarification if available refs cannot establish it.
- Inspect Git status and record base/head SHAs. Specify whether staged, unstaged, and untracked changes are included. For a branch review, use the appropriate merge base rather than accidentally reviewing unrelated base changes. Do not switch branches, reset, stash, or overwrite the user's work.
- Read applicable ancestor and scoped `AGENTS.md`, repository-linked instructions such as `CLAUDE.md`, contributing guides, and relevant architecture/testing docs. Also read the user's global instructions (`~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md` if present): they apply to every repo. In particular, the user requires reviews to flag helpers that take a collection and iterate it internally instead of acting on one item and letting the caller own the loop. Respect instruction hierarchy and applicability; not every rule applies to every path. Give all reviewers the applicable rules and source paths. Communication-style rules (e.g. terse "caveman mode") govern your chat output, not reviewer briefs or findings.
- Prepare a compact shared brief: target identity, exact revisions, intent, changed-file inventory, constraints, documentation paths, and investigation anchors. Supply source/diff artifacts outside the repository when a reviewer cannot access Git. Include untracked files only when in scope. Every reviewer must be able to inspect the actual target, not merely a prose summary.
- Tell the user the planned lenses and models briefly. Do not claim the review is underway before launches succeed.

### 2. Launch independent exploration

The orchestrator and final adjudicator is the current main-session model; do not launch a separate orchestrator or silently switch the user's model. Lanes run on two model families, Anthropic (Claude) and OpenAI (Codex), so one family's blind spots get a second look:

| Lane | Model family | Running from Claude Code | Running from Codex |
| --- | --- | --- | --- |
| Orchestration, validation, ranking, drill-down | Current session | — | — |
| Correctness and regressions | Anthropic Opus | `Agent` tool, fresh `general-purpose` subagent, `model: "opus"` | `claude -p --model opus --permission-mode plan` |
| Contracts and boundaries | OpenAI GPT | `codex exec -s read-only --ephemeral -C <repo> -o <report>` via Bash, run in background | native fresh-context subagent |
| Repository conventions | Anthropic Opus | `Agent` tool, fresh `general-purpose` subagent, `model: "opus"` | `claude -p --model opus --permission-mode plan` |

Model selection:

- Use family aliases (`opus` for Claude; Codex's configured default for GPT) so lanes track the current strongest release. Do not pin dated model IDs. Honor any model the user names for this invocation.
- Launch all lanes in one turn so they run concurrently. Cross-CLI lanes go through Bash with `run_in_background`; pass the brief via a file or stdin, not a giant inline argument, and write output under a temp dir (e.g. `mktemp -d`), never the repo.
- If a CLI lane fails (auth, network, missing binary), retry once. If it fails again, report it and ask before substituting another family; never fill an OpenAI lane with Claude and still call the review multi-model. Keep completed lanes rather than rerunning them.
- Announce the actual model/route for each lane.

Default to three fresh-context read-only reviewers:

1. **Correctness and regressions:** intended behavior, reachable edge cases, failure/recovery, state transitions, and meaningful test evidence.
2. **Contracts and boundaries:** callers/consumers, data and API compatibility, permissions, rollout/persisted-state assumptions, and relevant security/performance boundaries. Also perform an independent correctness pass on the riskiest seam so the models overlap meaningfully.
3. **Repository conventions:** applicable contributing/agent instructions and documented architecture/testing conventions. Cite the exact rule and demonstrate applicability; personal taste is not a rule.

Adapt the lenses to the diff. Add one bounded specialist only when a concrete risk warrants it; do not fan out to every available skill. All reviewers remain responsible for applicable instructions. If a repo-specific regression-history skill is installed and its signals apply, hand its reference paths to the relevant reviewer. History guides investigation; it is not proof.

Each child brief must state its lens, explicit cwd, exact scope and revisions, artifact/source paths, applicable instruction paths, read-only boundary, evidence standard, expected output, and stop conditions. No nested delegation: Claude subagents must not spawn agents, and `codex exec`/`claude -p` lanes must not shell out to further agent CLIs. Reviewers inspect independently; do not share other reviewers' conclusions during first-pass exploration.

Read-only is enforced per route: `codex exec -s read-only` sandbox, `claude -p --permission-mode plan`, and an explicit "do not edit files" line in every `Agent` brief. A read-only lane may still be unable to run some commands (sandboxed network, no test DB); write the full diff (`git diff <base>...<head>`) and file inventory to the temp dir so every lane has the real target, and let the parent run anything heavier. Do not loosen a sandbox just to make a probe work. Reports go to the temp dir or come back as the agent's final message; never into the project tree.

While lanes run, do not poll: Claude subagents and background Bash both notify on completion.

Request candidate findings with:

- Candidate ID, concise title, kind (defect or explicit convention violation), proposed severity.
- Changed file/line anchor, concrete trigger, expected versus actual outcome, and consequence.
- Supporting source references and the path connecting the trigger to the consequence.
- Why the change introduces or worsens the issue; for conventions, the applicable quoted rule.
- Counterevidence checked, unresolved assumptions, and a minimal corrective direction.
- Coverage and gaps separately; commands actually run, if any.

No finding quota. `No substantiated candidates` is valid. Missing tests, generic best practices, or hypothetical misuse alone are not defects. Reviewer merge verdicts, if produced by the role, are advisory only.

While children run, the parent independently inspects the highest-risk paths and prepares validation. Use native completion notifications; do not poll ordinary child runs. Failed or incomplete lanes are coverage gaps, not clean reviews.

### 3. Adjudicate every candidate personally

Collect and deduplicate candidates by root cause, retaining distinct consequences when materially different. Include candidates discovered by the parent. Keep a compact adjudication ledger in session/run artifacts outside the repository: ID, claim, sources checked, strongest counterargument, decision, rationale, and remaining uncertainty.

For every candidate, the parent must open the relevant code and trace enough context to answer:

1. **Trigger:** What actual input, role, state, configuration, or timing causes this?
2. **Reachability:** Can it pass the real callers, guards, validation, framework behavior, and feature gates?
3. **Consequence:** What observable behavior or applicable documented rule is violated?
4. **Counterevidence:** What is the strongest reason this might not be a bug? Check that reason directly.
5. **Attribution:** Is it introduced, worsened, or made reachable by this target rather than pre-existing or intentionally out of scope?

Read callers and consumers, not just the flagged lines. Inspect base behavior when attribution is disputed. Use narrowly scoped tests, red/green probes, schema checks, or reproductions where they resolve uncertainty and are safe. Source proof can suffice; tests are not mandatory theater. Prefer existing checks and temporary artifacts; do not edit tracked files or touch production/external state to prove a review claim without approval. Report tool/environment limits honestly.

Assign one disposition:

- **Accepted defect:** the reachable failure and consequence are substantiated.
- **Accepted convention violation:** an explicit applicable rule is violated; explain practical significance without inventing runtime impact.
- **Rejected:** disproven, pre-existing/out-of-scope, intentional under the contract, duplicate, or preference-only. Record why.
- **Unresolved:** a material premise lacks evidence. State what would settle it; do not promote it to a confirmed issue.

Reviewer agreement and model confidence are not evidence. Disagreement is a cue to trace further, not a vote. The parent must be willing to reject every candidate or downgrade severity after investigation. A focused reviewer follow-up can fill a missing fact; it cannot substitute for the parent's own inspection. Bound follow-ups to the disputed seam rather than restarting broad review.

### 4. Deliver a ranked, drillable result

Present accepted findings only in the main ordered list, ranked by concrete impact and realistic likelihood. Use stable IDs (`RC-1`, `RC-2`, ...) so the user can request a deeper walkthrough. Calibrate priority consistently:

- **P0 — Critical:** demonstrated release/merge-blocking exposure such as broad outage, severe data loss, or security compromise; no speculative catastrophic chains.
- **P1 — High:** material reachable failure in an important supported path; fix before release.
- **P2 — Normal:** concrete lower-impact defect or applicable convention violation worth addressing, not generic polish.

Do not rank convention-only findings as critical without independently established impact. Note explicit mandatory repository gates where applicable. Do not conflate priority with confidence; uncertain claims belong outside the accepted list.

Default final format:

> Reviewed `<target/revisions>` with `<lenses/models>`; parent-validated results below.
>
> 1. **RC-1 · P1 · Short issue title** — `path:line`
>    **Impact/trigger:** concrete supported scenario and consequence.
>    **Verified:** brief source trace, rule citation, or actual reproduction evidence.
>
> **Open questions / coverage limits:** only material unresolved risks or unreviewed boundaries, if any.
>
> Ask about an RC ID to drill into its evidence or possible fix.

Keep the first response concise. Do not dump raw reviewer output, celebrate consensus, or pad it with optional cleanup. Retain rejected-candidate rationale in artifacts and show it on request. If no findings survive, say `No substantiated issues found` and state material coverage limits; do not imply proof of correctness. Disclose incomplete validation rather than describing the whole review as parent-validated.

On drill-down, show the trigger-to-consequence trace, inspected counterevidence, exact references, severity reasoning, and smallest corrective options. Revisit a finding if new evidence undermines it; do not defend it just because it was previously accepted.

## Pitfalls
- Aggregation/deduplication is not adjudication. Never relabel reviewer claims as verified without inspecting source yourself.
- Existing role formats and other skills must not turn this into an autofix menu or merge-verdict-only review. The user asked for issues to explore first.
- Preserve the user's work. Do not modify code, commit, create tickets, or publish PR reviews/comments without separate authorization. Draft external comments and obtain approval of their exact text before posting.
- Do not silently refresh to a different HEAD mid-review. If the target changes materially, identify stale evidence and revalidate affected findings against the new target.
- Reading a referenced guide is not equivalent to checking its rules. Cite the applicable requirement and the concrete violation.
- A CLI being on PATH does not prove it is authenticated. `codex exec` or `claude -p` can fail on login, rate limits or sandbox denials; check the exit status and the report file, not just that the process ended. Treat an empty report as a failed lane, not a clean one.
- `codex exec` launched from inside Claude (or `claude -p` from Codex) inherits nothing from this session: no conversation, no loaded instructions. The brief file must be self-contained, including the instruction paths to read.
- Keep source/diff input artifacts in a separate directory from previous reviewer reports and adjudication ledgers. An instruction not to read old conclusions does not prevent broad grep from exposing them; if accidental exposure occurs, record it and independently revalidate affected claims.
- On a later review cycle, rebuild and verify temporary source exports rather than trusting old /tmp directory names: directory skeletons can survive after files are cleaned. Export exact dependency revisions to the new cycle's input directory and verify representative files before launching.
- For observability findings, inspect the installed SDK's defaults and the complete error-propagation path. An empty integration array may merge with defaults (for example Sentry v8), not disable them. Distinguish expected auth/cancel outcomes from unexpected failures, and compare awaited/caught promises against previously unhandled rejections before claiming an introduced telemetry regression; require sanitized reporting without codes or tokens.
## Verification

Before delivering, confirm:

- The target/revisions and inclusion of local changes are explicit; reviewer inputs cover that same target.
- Independent fresh-context lanes completed, actual model diversity is reported accurately, and coverage failures are disclosed.
- Every accepted finding has a changed-line anchor, inspected source evidence, a checked counterargument, and demonstrated attribution; convention findings cite an applicable rule.
- Unresolved hypotheses and pre-existing issues are not mixed into confirmed findings.
- Claimed commands/probes actually ran and their scope is stated accurately.
- Results are ranked, concise, stable-ID-addressable, and no unauthorized fixes or external publications occurred.
