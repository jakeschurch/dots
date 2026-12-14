{
  lib,
  flake,
  pkgs,
  config,
  ...
}:
let
  inherit (flake) inputs;
  inherit (inputs) self;
in
{
  imports = [
    self.darwinModules.default
  ];

  system.primaryUser = "jake";
  nixpkgs.hostPlatform = lib.mkDefault "aarch64-darwin";

  # GUI machine: home modules gated on this get their desktop apps (Slack, Bitwarden GUI).
  profiles.desktop.enable = true;

  home-manager.useGlobalPkgs = true;
  home-manager.useUserPackages = true;

  homebrew.brews = [ "displayplacer" ];

  environment.systemPackages = with pkgs; [
    awscli2
    nodejs_22
    pnpm
    hasura-cli
    ngrok
    eksctl
    (writeShellApplication {
      name = "restore-displays";
      # Apply explicitly: this monitor is not always connected.
      text = ''
        exec ${config.homebrew.prefix}/bin/displayplacer "id:4422B660-BE89-439A-90FA-513EE9571C4D res:1440x3440 hz:60 color_depth:8 enabled:true scaling:off origin:(0,0) degree:270"
      '';
    })
  ];
}
