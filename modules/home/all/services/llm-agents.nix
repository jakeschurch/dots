{
  config,
  flake,
  lib,
  pkgs,
  ...
}:
let
  inherit (flake) inputs;

  llmAgents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
  scopeEnabled = config.programs.agent-scope.enable;

  agentDesktop = llmAgents.agent-desktop;
  desktopPlatform = if pkgs.stdenv.hostPlatform.isDarwin then "macos" else "linux";

  humanizer = pkgs.fetchFromGitHub {
    owner = "blader";
    repo = "humanizer";
    rev = "a32f24407364c74c812b43c15926d638bee1e072";
    hash = "sha256-QlDk018RSGwHeLbPGQXSvtFpQTSsD+3pEVdaigTb3zQ=";
  };

  # 2026-11-12: executable wrappers also cover noninteractive fish/zsh and
  # agent-deck/editor launches. Absolute package paths avoid wrapper recursion.
  scopedAgent =
    name: package:
    if scopeEnabled then
      pkgs.symlinkJoin {
        name = "${name}-scoped";
        paths = [
          (pkgs.writeShellScriptBin name ''
            exec ${pkgs.systemd}/bin/systemd-run --user --scope --slice=agents.slice --quiet -- ${lib.getExe' package name} "$@"
          '')
          package
        ];
      }
    else
      package;

  # agent-deck's TestRuntimeHealthHeadlessWebStartup binds a TCP socket, which
  # the darwin sandbox denies ("bind: operation not permitted"); linux passes
  # because its sandbox netns has loopback up. Normally harmless: numtide
  # prebuilds agent-deck and we substitute it, so the test never runs here.
  #
  # Flip this to true only when numtide has not yet published the version we
  # pin. It skips the test so the build succeeds -- but overrideAttrs changes
  # the output hash, so it also guarantees a cache miss and a ~6min local
  # build on every bump. Flip back once cache.numtide.com catches up.
  skipSandboxUnsafeAgentDeckTests = false;

  agent-deck =
    if skipSandboxUnsafeAgentDeckTests && pkgs.stdenv.hostPlatform.isDarwin then
      llmAgents.agent-deck.overrideAttrs (old: {
        checkFlags = (old.checkFlags or [ ]) ++ [
          "-skip=TestRuntimeHealthHeadlessWebStartup"
        ];
      })
    else
      llmAgents.agent-deck;

  # codex >= 0.159 starts a shared app-server daemon by default, which copies
  # its own package into ~/.codex and requires a codex-package.json beside
  # bin/codex. The nix build ships bare binaries, so every invocation dies with
  # "this CLI has no complete local package". Force the in-process server.
  # Drop once llm-agents.nix ships the packaged layout.
  codex = pkgs.symlinkJoin {
    name = "codex-${llmAgents.codex.version}";
    paths = [ llmAgents.codex ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/codex --add-flags --no-daemon
    '';
  };

  codex-alt = pkgs.writeShellScriptBin "codex-alt" ''
    export CODEX_HOME="$HOME/.codex-alt"
    exec ${lib.getExe' codex "codex"} "$@"
  '';

  codexPlugins = {
    caveman = {
      repo = "JuliusBrussee/caveman";
      plugins = [ "caveman" ];
    };
    heydamir = {
      repo = "heydamir/unslop";
      plugins = [ "unslop" ];
    };
    ponytail = {
      repo = "DietrichGebert/ponytail";
      plugins = [ "ponytail" ];
    };
  };

  installCodexPlugins = pkgs.writeShellScript "install-codex-plugins" ''
    set -euo pipefail
    cd "$HOME"
    export PATH="${lib.makeBinPath [ pkgs.git ]}:$PATH"

    # Longer URL prefixes keep public plugin clones off the global SSH rewrite.
    export GIT_CONFIG_COUNT=${toString (builtins.length (builtins.attrNames codexPlugins))}
    ${lib.concatStringsSep "\n" (
      lib.imap0 (
        i: marketplace:
        let
          url = "https://github.com/${codexPlugins.${marketplace}.repo}";
        in
        ''
          export GIT_CONFIG_KEY_${toString i}=${lib.escapeShellArg "url.${url}.insteadOf"}
          export GIT_CONFIG_VALUE_${toString i}=${lib.escapeShellArg url}
        ''
      ) (builtins.attrNames codexPlugins)
    )}

    codex=${lib.getExe' codex "codex"}
    jq=${lib.getExe pkgs.jq}
    grep=${lib.getExe pkgs.gnugrep}

    marketplaces=$("$codex" plugin marketplace list --json | "$jq" -r '.marketplaces[].name')
    installed=$("$codex" plugin list --json | "$jq" -r '.installed[].pluginId')

    ${lib.concatMapAttrsStringSep "\n" (marketplace: { repo, plugins }: ''
      if ! "$grep" -Fxq -- ${lib.escapeShellArg marketplace} <<< "$marketplaces"; then
        "$codex" plugin marketplace add ${lib.escapeShellArg repo}
      fi
      for plugin in ${lib.escapeShellArgs (map (name: "${name}@${marketplace}") plugins)}; do
        if ! "$grep" -Fxq -- "$plugin" <<< "$installed"; then
          "$codex" plugin add "$plugin"
        fi
      done
    '') codexPlugins}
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
    if [[ -L "$target" && "$(${pkgs.coreutils}/bin/readlink -- "$target")" == "$source" ]]; then
      exit 0
    elif [[ -L "$target" && "$target" -ef "$source" ]]; then
      ${pkgs.coreutils}/bin/ln -sTf -- "$source" "$target"
    else
      ${pkgs.coreutils}/bin/mkdir -p -- "$HOME/.claude"
      ${pkgs.coreutils}/bin/ln -sT -- "$source" "$target"
    fi
  '';

  # Serena MCP via uvx. Its Pillow wheel dlopens libz.so.1, which the system
  # NIX_LD_LIBRARY_PATH lacks; extend it here only, not globally.
  serena-mcp = pkgs.writeShellScriptBin "serena-mcp" ''
    export NIX_LD_LIBRARY_PATH="''${NIX_LD_LIBRARY_PATH:+$NIX_LD_LIBRARY_PATH:}${pkgs.zlib}/lib"
    exec ${pkgs.uv}/bin/uvx --from git+https://github.com/oraios/serena serena start-mcp-server "$@"
  '';

  # Plugins installed for both Claude Code and Codex. Each agent keeps its own
  # plugin state (Claude: settings.json, Codex: self-mutating config.toml), so
  # installing through one CLI never reaches the other. Only list marketplaces
  # that ship a manifest for both (.claude-plugin/ and .agents/plugins/) under
  # the same plugin@marketplace id. Add-only: removing an entry won't uninstall.
  sharedPlugins = [
    {
      marketplace = "ponytail";
      plugin = "ponytail";
      repo = "DietrichGebert/ponytail";
    }
  ];

  claudeSettings = "${config.home.homeDirectory}/.dots/modules/home/all/services/claude/settings.json";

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
in
{
  imports = [
    {
      options.programs.agent-scope.enable = lib.mkEnableOption "soft resource controls for agent CLI launches";
    }
  ];
  assertions = [
    {
      assertion = !scopeEnabled || pkgs.stdenv.hostPlatform.isLinux;
      message = "programs.agent-scope requires a Linux systemd user manager";
    }
  ];

  systemd.user.slices = lib.mkIf scopeEnabled {
    agents = {
      Unit.Description = "Interactive coding agents";
      Slice = {
        IOAccounting = true;
        IOWeight = 20;
        CPUWeight = 20;
        MemoryHigh = "16G";
        # Soft limits only: MemoryMax remains unset.
      };
    };
  };

  home.packages = [
    agent-deck
    agentDesktop
    (scopedAgent "claude" llmAgents.claude-code)
    (scopedAgent "codex" codex)
    (scopedAgent "codex-alt" codex-alt)
    pkgs.rtk
    serena-mcp
  ];

  # Skills live in ./agent-skills/{shared,claude,codex}/<name>/SKILL.md.
  # shared -> both agents, claude/codex -> that agent only. Linked per skill
  # (not the whole dir) so ~/.claude/skills/synced (claude.ai sync) survives,
  # and out of store so edits apply on next session start without a rebuild.
  home.file =
    let
      skillsSrc = ./agent-skills;
      skillsLive = "${config.home.homeDirectory}/.dots/modules/home/all/services/agent-skills";
      skillsIn =
        bucket:
        builtins.attrNames (
          lib.filterAttrs (_: type: type == "directory") (builtins.readDir (skillsSrc + "/${bucket}"))
        );
      linkBucket =
        target: bucket:
        lib.listToAttrs (
          map (name: {
            name = "${target}/${name}";
            value = {
              source = config.lib.file.mkOutOfStoreSymlink "${skillsLive}/${bucket}/${name}";
              force = true;
            };
          }) (skillsIn bucket)
        );
      linkPackagedSkills =
        target:
        lib.mapAttrs' (name: source: lib.nameValuePair "${target}/${name}" { inherit source; }) {
          agent-desktop = "${agentDesktop}/share/skills/agent-desktop/agent-desktop";
          "agent-desktop-${desktopPlatform}" =
            "${agentDesktop}/share/skills/agent-desktop/agent-desktop-${desktopPlatform}";
          "humanizer/SKILL.md" = "${humanizer}/SKILL.md";
        };
    in
    linkPackagedSkills ".claude/skills"
    // linkPackagedSkills ".agents/skills"
    // linkBucket ".claude/skills" "shared"
    // linkBucket ".claude/skills" "claude"
    // linkBucket ".agents/skills" "shared"
    // linkBucket ".agents/skills" "codex";

  home.activation.linkClaudeSettings = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    run ${linkClaudeSettings}
  '';

  home.activation.installCodexPlugins = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${installCodexPlugins}
  '';

  # Network-dependent CLI calls only run for entries missing locally, and never
  # fail the switch. New Codex plugin hooks still need trusting via /hooks.
  home.activation.sync-shared-agent-plugins = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    export PATH="${pkgs.git}/bin:$PATH"
    jq=${pkgs.jq}/bin/jq
    claude=${llmAgents.claude-code}/bin/claude
    codex=${codex}/bin/codex
    settings=${lib.escapeShellArg claudeSettings}
    codexConfig="${config.home.homeDirectory}/.codex/config.toml"

    # Rewrites settings sorted (its committed layout), only when content changes,
    # so repeat activations leave the git-tracked file untouched.
    normalizeClaudeSettings() {
      tmp=$(mktemp)
      $jq -S --indent 2 --argjson plugins ${lib.escapeShellArg (builtins.toJSON sharedPlugins)} '
        reduce $plugins[] as $p (.;
          .extraKnownMarketplaces[$p.marketplace] //= {source: {source: "github", repo: $p.repo}}
          | .enabledPlugins["\($p.plugin)@\($p.marketplace)"] //= true)
      ' "$settings" > "$tmp"
      if cmp -s "$tmp" "$settings"; then rm -f "$tmp"; else run cp "$tmp" "$settings"; rm -f "$tmp"; fi
    }

    syncPlugin() {
      id="$2@$1" repo=$3
      if ! $claude plugin list --json 2>/dev/null | $jq -e --arg id "$id" 'any(.[]; .id == $id)' >/dev/null; then
        run $claude plugin marketplace add "$repo" || echo "warning: claude marketplace add $repo failed" >&2
        run $claude plugin install "$id" || echo "warning: claude plugin install $id failed" >&2
      fi
      if ! grep -qF "[plugins.\"$id\"]" "$codexConfig" 2>/dev/null; then
        run $codex plugin marketplace add "$repo" || echo "warning: codex marketplace add $repo failed" >&2
        run $codex plugin add "$id" || echo "warning: codex plugin add $id failed" >&2
      fi
    }

    [ -f "$settings" ] && normalizeClaudeSettings
    ${lib.concatMapStrings (p: ''
      syncPlugin ${
        lib.escapeShellArgs [
          p.marketplace
          p.plugin
          p.repo
        ]
      }
    '') sharedPlugins}
    # Claude's CLI reorders keys when it installs; restore the sorted layout.
    [ -f "$settings" ] && normalizeClaudeSettings
  '';

  home.activation.enable-caveman-for-agents = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    start='<!-- BEGIN CAVEMAN GLOBAL -->'
    end='<!-- END CAVEMAN GLOBAL -->'

    # Only Claude Code reads the static block; Codex gets caveman from the
    # caveman plugin's SessionStart hook, so strip stale copies elsewhere.
    for file in \
      "${config.home.homeDirectory}/CLAUDE.md" \
      "${config.home.homeDirectory}/AGENTS.md" \
      "${config.home.homeDirectory}/GEMINI.md"
    do
      [ -f "$file" ] || continue
      ${pkgs.gnused}/bin/sed -i "/$start/,/$end/d" "$file"
      if [ ! -s "$file" ] || ! ${pkgs.gnugrep}/bin/grep -q '[^[:space:]]' "$file"; then
        rm -f "$file"
      fi
    done
    file="${config.home.homeDirectory}/CLAUDE.md"
    touch "$file"
    # Drop trailing blank lines so repeated activations don't accumulate them.
    ${pkgs.gnused}/bin/sed -i -e :a -e '/^\n*$/{$d;N;ba' -e '}' "$file"
    if [ -s "$file" ]; then
      printf '\n' >> "$file"
    fi
    cat ${cavemanBlock} >> "$file"

    # Standalone caveman skills duplicate the caveman plugin's bundled copies.
    for skill in caveman caveman-commit caveman-review caveman-compress caveman-help caveman-stats cavecrew; do
      link="${config.home.homeDirectory}/.agents/skills/$skill"
      if [ -L "$link" ]; then
        rm -f "$link"
      fi
      rm -rf "${config.home.homeDirectory}/.codex/skills/$skill"
    done
    rmdir --ignore-fail-on-non-empty "${config.home.homeDirectory}/.agents/skills" 2>/dev/null || true
  '';
}
