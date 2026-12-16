{ flake, pkgs, ... }:
{
  home.packages = with pkgs; [
    flake.inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.chatgpt
    pngpaste
  ];

  launchd.agents.raycast = {
    enable = true;
    config = {
      ProgramArguments = [
        "/usr/bin/open"
        "-g"
        "-a"
        "/Applications/Raycast.app"
      ];
      RunAtLoad = true;
      LimitLoadToSessionType = "Aqua";
    };
  };

  imports = [
    ./aerospace.nix
  ];
}
