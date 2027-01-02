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
  # Gas City 1.5.3 rejects the bundled Beads 1.5.0.
  gascity = (llmAgents.gascity.override { inherit (pkgs) beads dolt; }).overrideAttrs (old: {
    # Only the gascity template gets the custom Mayor. Minimal also uses mayor.md.
    postPatch = (old.postPatch or "") + ''
      cp ${../../programs/gascity/mayor.template.md} cmd/gc/prompts/mayor.template.md
      cp ${../../programs/gascity/mayor-handbacks.toml} cmd/gc/mayor-handbacks.toml
      substituteInPlace internal/config/config.go \
        --replace-fail 'city := WizardCityWithProviders(name, defaultProvider, providers)' \
          'city := WizardCityWithProviders(name, defaultProvider, providers)
        city.Agents[0].PromptTemplate = "prompts/mayor.template.md"'
    '';
    # Codex shells pass the public wake epoch and filter private tokens.
    patches = (old.patches or [ ]) ++ [
      ./gascity-1.5.3.patch
      ./mayor-handbacks.patch
      ./nudge-maintenance.patch
      ./drain-hold.patch
    ];
    postInstall = (old.postInstall or "") + ''
      makeWrapper ${lib.getExe pkgs.python3} "$out/bin/gc-mayor-handbacks" \
        --prefix PATH : "$out/bin:${
          lib.makeBinPath [
            pkgs.rtk
            pkgs.beads
          ]
        }" \
        --add-flags "-I ${../../programs/gascity/mayor_handbacks.py}"
    '';
  });
  scopeEnabled = config.programs.agent-scope.enable;

  # 2026-11-12: executable wrappers also cover noninteractive fish/zsh and
  # editor launches. Absolute package paths avoid wrapper recursion.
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

  codex = pkgs.codex-bin;

  codex-alt = pkgs.writeShellScriptBin "codex-alt" ''
    export CODEX_HOME="$HOME/.codex-alt"
    exec ${lib.getExe' codex "codex"} -c tui.vim_mode_default=true "$@"
  '';

  activatePlugins = pkgs.callPackage ./plugins.nix {
    inherit codex;
    claude = llmAgents.claude-code;
  };

  # Serena MCP via uvx. Its Pillow wheel dlopens libz.so.1, which the system
  # NIX_LD_LIBRARY_PATH lacks; extend it here only, not globally.
  serena-mcp = pkgs.writeShellScriptBin "serena-mcp" ''
    export NIX_LD_LIBRARY_PATH="''${NIX_LD_LIBRARY_PATH:+$NIX_LD_LIBRARY_PATH:}${pkgs.zlib}/lib"
    exec ${pkgs.uv}/bin/uvx --from git+https://github.com/oraios/serena serena start-mcp-server "$@"
  '';

in
{
  _module.args.gascity = gascity;

  imports = [
    ./claude.nix
    ./skills.nix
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
        MemoryHigh = "20G";
        # Soft limits only: MemoryMax remains unset.
      };
    };
  };

  home.packages = [
    pkgs.agentmaster
    llmAgents.agent-desktop
    gascity
    pkgs.dolt # gc init requires an author set with dolt config.
    activatePlugins
    (scopedAgent "claude" llmAgents.claude-code)
    (scopedAgent "codex" codex)
    (scopedAgent "codex-alt" codex-alt)
    pkgs.rtk
    serena-mcp
  ];

  home.activation.activateAgentPlugins = lib.hm.dag.entryAfter [ "linkClaudeSettings" ] ''
    run ${lib.getExe activatePlugins}
  '';
}
