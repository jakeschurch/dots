{
  flake,
  ...
}:
let
  inherit (flake) inputs;
  inherit (inputs) self;
in
{
  imports = [
    ./configuration.nix
    ./disko-config.nix
    ./hardware.nix
    ./boot.nix
    ./storage.nix
    ./agents.nix
    ./cluster.nix
    ./disaster-cache.nix
    ./hyprland.nix
    ./greetd.nix
    ./vial.nix
    # ./vpets.nix # bongocat disabled
    (self + "/modules/nixos/tablet.nix")
    (self + "/modules/nixos/smartctl.nix")
    self.nixosModules.default
    inputs.disko.nixosModules.disko
    inputs.xremap-flake.nixosModules.default
    inputs.vmetal.nixosModules.microvm-host
    inputs.vmetal.nixosModules.k3s-cluster
  ];
}
