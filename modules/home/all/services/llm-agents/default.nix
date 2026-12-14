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

  # Keep using the Nix-pinned CLI without daemon-managed updates in ~/.codex.
  codex = pkgs.symlinkJoin {
    name = "codex-${pkgs.codex-bin.version}";
    paths = [ pkgs.codex-bin ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/codex --add-flags "--no-daemon -c tui.vim_mode_default=true"
    '';
  };

  codex-alt = pkgs.writeShellScriptBin "codex-alt" ''
    export CODEX_HOME="$HOME/.codex-alt"
    exec ${lib.getExe' codex "codex"} "$@"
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
        MemoryHigh = "16G";
        # Soft limits only: MemoryMax remains unset.
      };
    };
  };

  home.packages = [
    agent-deck
    llmAgents.agent-desktop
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
