#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
fixture=$(mktemp -d)
trap 'rm -rf "$fixture"' EXIT
export CLAUDE_CONFIG_DIR="$fixture" AGENT_PLUGINS="$fixture/plugins.json"
export GIT_CONFIG_GLOBAL="$fixture/gitconfig"
git config --file "$GIT_CONFIG_GLOBAL" url.ssh://git@github.com/.insteadOf https://github.com/
echo '{"example@market":{"repo":"org/example","agents":["claude","codex"]}}' >"$AGENT_PLUGINS"
echo '{"enabledPlugins":{"example@market":false}}' >"$fixture/settings.json"

claude() {
  [[ "$*" == "plugin list --json" || "$*" == "plugin marketplace list --json" ]] || echo "$*" >>"$CLAUDE_CONFIG_DIR/calls"
  echo '[]'
}
codex() {
  case "$*" in
    'plugin list --json') echo '{"installed":[]}' ;;
    'plugin marketplace list --json') echo '{"marketplaces":[]}' ;;
    'plugin marketplace add org/example')
      git ls-remote --get-url https://github.com/org/example.git >>"$CLAUDE_CONFIG_DIR/calls"
      return 1
      ;;
    *) echo "$*" >>"$CLAUDE_CONFIG_DIR/calls" ;;
  esac
}
export -f claude codex
bash ./activate.sh
[[ $(cat "$fixture/calls") == https://github.com/org/example.git ]]
jq -e '.enabledPlugins["example@market"] == false' "$fixture/settings.json" >/dev/null
