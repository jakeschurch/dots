{ pkgs, ... }:
{
  home.packages = with pkgs; [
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
