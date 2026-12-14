{ lib, pkgs, ... }:
let
  cavemanBlock = pkgs.writeText "caveman-global.md" ''
    <!-- BEGIN CAVEMAN GLOBAL -->
    ## Caveman Mode

    Terse like caveman. Technical substance exact. Only fluff die.
    Drop: articles, filler, pleasantries, hedging.
    Fragments OK. Short synonyms. Code unchanged.
    Pattern: [thing] [action] [reason]. [next step].
    ACTIVE EVERY RESPONSE. No revert after many turns. No filler drift.
    Code/commits/PRs: normal. Off: "stop caveman" / "normal mode".
    <!-- END CAVEMAN GLOBAL -->
  '';

  linkClaudeSettings = pkgs.writeShellScript "link-claude-settings" ''
    set -eu
    source="$HOME/.dots/modules/home/all/services/claude/settings.json"
    target="$HOME/.claude/settings.json"

    if [[ ! -f "$source" ]]; then
      echo "Missing Claude settings source: $source" >&2
      exit 1
    fi

    # Claude resolves one symlink hop before writing settings atomically.
    if [[ -L "$target" && "$target" -ef "$source" ]]; then
      if [[ "$(${pkgs.coreutils}/bin/readlink -- "$target")" != "$source" ]]; then
        ${pkgs.coreutils}/bin/ln -sTf -- "$source" "$target"
      fi
    else
      ${pkgs.coreutils}/bin/mkdir -p -- "$HOME/.claude"
      ${pkgs.coreutils}/bin/ln -sT -- "$source" "$target"
    fi

    # Replace only the managed block, leaving other agents' instructions alone.
    file="$HOME/CLAUDE.md"
    tmp=$(mktemp)
    trap 'rm -f "$tmp"' EXIT
    if [[ -f "$file" ]]; then
      ${pkgs.gawk}/bin/awk '
        /^<!-- BEGIN CAVEMAN GLOBAL -->$/ { managed=1; next }
        /^<!-- END CAVEMAN GLOBAL -->$/ { managed=0; next }
        managed { next }
        /^$/ { blanks++; next }
        { while (blanks > 0) { print ""; blanks-- } print; content=1 }
        END { if (managed) exit 1; if (content) print "" }
      ' "$file" > "$tmp"
    fi
    cat ${cavemanBlock} >> "$tmp"
    if ! cmp -s "$tmp" "$file"; then
      cp "$tmp" "$file"
    fi
  '';
in
{
  home.activation.linkClaudeSettings = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    run ${linkClaudeSettings}
  '';
}
