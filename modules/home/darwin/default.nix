{ flake, pkgs, ... }:
{
  home.packages =
    with pkgs;
    [
      flake.inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.chatgpt
      pngpaste
    ]
    ++ lib.optionals (stdenv.hostPlatform.system == "aarch64-darwin") [
      lean4-bin
      lean-fmt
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
