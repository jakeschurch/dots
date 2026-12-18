#!/usr/bin/env bash
set -euo pipefail
cd "$HOME"
settings="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"
jq -e 'type == "object"' "$settings" >/dev/null

sync_plugins() {
  local agent=$1 install=$2 plugin_filter=$3 marketplace_filter=$4
  local installed marketplaces id repo marketplace
  local GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0
  if ! installed=$(timeout --foreground 30 "$agent" plugin list --json | jq -r "$plugin_filter") ||
    ! marketplaces=$(timeout --foreground 30 "$agent" plugin marketplace list --json | jq -r "$marketplace_filter"); then
    echo "warning: could not list $agent plugins or marketplaces, skipping sync" >&2
    return 0
  fi

  while IFS=$'\t' read -r id repo; do
    if [[ "$agent" == claude ]] && jq -e --arg id "$id" '.enabledPlugins[$id] == false' "$settings" >/dev/null; then
      continue
    fi
    marketplace=${id#*@}
    # A longer prefix overrides the global GitHub-to-SSH rewrite for this repo.
    export GIT_CONFIG_COUNT=1
    export GIT_CONFIG_KEY_0="url.https://github.com/$repo.insteadOf"
    export GIT_CONFIG_VALUE_0="https://github.com/$repo"
    if ! grep -Fxq -- "$marketplace" <<<"$marketplaces"; then
      if ! "$agent" plugin marketplace add "$repo"; then
        echo "warning: $agent could not add $repo, skipping $id" >&2
        continue
      fi
      marketplaces+=$'\n'"$marketplace"
    fi
    if ! grep -Fxq -- "$id" <<<"$installed"; then
      "$agent" plugin "$install" "$id" || echo "warning: $agent could not install $id" >&2
    fi
  done < <(jq -r --arg agent "$agent" '
    to_entries[] | select(.value.agents | index($agent)) | [.key, .value.repo] | @tsv
  ' "$AGENT_PLUGINS")
}

sync_plugins codex add '.installed[].pluginId' '.marketplaces[].name'
sync_plugins claude install '.[].id' '.[].name'

# Restore the tracked layout after Claude writes settings. Explicit false wins.
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
jq -Se --slurpfile plugins "$AGENT_PLUGINS" '
  reduce ($plugins[0] | to_entries[] | select(.value.agents | index("claude"))) as $p (.;
    .extraKnownMarketplaces[$p.key | split("@")[1]] //= {source: {source: "github", repo: $p.value.repo}}
    | .enabledPlugins = ({($p.key): true} + .enabledPlugins))
' "$settings" >"$tmp"
if ! cmp -s "$tmp" "$settings"; then
  cp "$tmp" "$settings"
fi
