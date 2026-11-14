{ flake, ... }:
let
  inherit (flake) inputs;
  inherit (inputs) self;
in
{
  # nixos-unified autoWire discovers this as nixosConfigurations.r720.
  imports = [
    ./configuration.nix
    ./disko-config.nix
    ./hardware.nix
    ./cluster.nix
    ./storage.nix
    (self + "/modules/nixos/smartctl.nix")
    self.nixosModules.default
    inputs.disko.nixosModules.disko
  ];
  # 2026-11-13: deliberately no vmetal microvm-host/k3s-cluster imports yet.
  # Their VM, routing and age-key requirements belong to margo-0u0.160's
  # separately gated design track; this draft installs only a physical host.
}
