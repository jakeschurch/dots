# Usage accounting

Pick a comparable unit, such as one verified settlement or one accepted fix. Use existing counters or authorized logs. Keep transcripts local and extract aggregates only. Skip instrumentation when the extra work would outweigh its value.

- **Codex** uses cumulative snapshots in local rollout JSONL. For a known rollout, the following reads the last available snapshot in the tail. Empty output means unknown. Do not sum snapshots. For one interval, subtract its start from its end in the same continuous session and reject resets. Cached input is included in input, and reasoning is included in output.
- **Claude API** reports ordinary input, cache creation, cache reads and output separately. Count final usage once per request, including retries. Keep cache writes with different lifetimes separate when pricing them. Use provider billing totals where available.
- **Agent work** may span several sessions. Include worker costs once, label missing coverage, and keep overlapped elapsed time separate from total compute. With no telemetry, use relative estimates based on observed repeated reads, tool calls, waits or rework.

```bash
rtk proxy tail -n 200 "$rollout" | rtk proxy jq -Rrc '
  fromjson? | select(.type=="event_msg" and .payload.type=="token_count")
  | .payload.info.total_token_usage
  | select(.input_tokens != null and .output_tokens != null)
  | {input_tokens, cached_input_tokens, output_tokens, reasoning_output_tokens}
' | rtk tail -n 1
```

For a cost comparison, divide the total cost of all attempts by verified completions. With zero completions, report spend and failure causes. Report measured, estimated and projected values separately. Compute currency only with applicable billing data or verified rates. A cache hit alone gives no dollar estimate.

Adapted from [Anthropic’s Claude API cost-optimization workflow](https://github.com/anthropics/skills/blob/main/skills/claude-api/shared/cost-optimization.md).
