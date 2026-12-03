{
  flake,
  osConfig,
  lib,
  pkgs,
  ...
}:
let
  inherit (flake) inputs;
  inherit (pkgs.stdenv.hostPlatform) isLinux;
  desktopServer = lib.getExe pkgs.hyprland-computer-use;
  codex-hyprland = pkgs.writeShellApplication {
    name = "codex-hyprland";
    text = ''
      exec codex -c 'mcp_servers.hyprland_desktop={command="${desktopServer}",args=["--connect"],env_vars=["XDG_RUNTIME_DIR"]}' "$@"
    '';
  };
in
{
  imports = [ ./tablet.nix ];

  config = lib.mkIf (isLinux && osConfig.profiles.desktop.enable) {
    # Lua config (Hyprland 0.55+) — takes precedence over any generated hyprland.conf
    xdg.configFile."hypr/hyprland.lua".source =
      "${inputs.self}/configurations/nixos/apollo/hyprland.lua";

    home.packages = [
      pkgs.confetti
      pkgs.hyprland-computer-use
      codex-hyprland
    ];

    systemd.user.services.hyprland-computer-use = {
      Unit = {
        Description = "Hyprland desktop MCP server";
        After = [ "wayland-session-waitenv.service" ];
        PartOf = [ "graphical-session.target" ];
        ConditionEnvironment = "HYPRLAND_INSTANCE_SIGNATURE";
      };
      Service = {
        ExecStart = "${desktopServer} --serve";
        RuntimeDirectory = "hyprland-computer-use";
        RuntimeDirectoryMode = "0700";
        UMask = "0077";
        Restart = "on-failure";
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };
  };
}
