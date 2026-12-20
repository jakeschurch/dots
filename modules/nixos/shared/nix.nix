{
  flake,
  pkgs,
  lib,
  config,
  ...
}:

let
  inherit (flake) inputs;
  inherit (inputs) self;

  cachesData = import ../../data/caches.nix;
  clusterHost = config.services.k3s-cluster.enable or false;
in
{
  sops.secrets.netrc = {
    sopsFile = self + "/secrets/netrc.yaml";
    owner = "root";
    mode = "0400";
    path = "/etc/nix/netrc";
  };

  sops.secrets.github-token = {
    sopsFile = self + "/secrets/netrc.yaml";
    key = "github-token";
    owner = "root";
    mode = "0400";
  };

  system.activationScripts.nix-access-tokens = {
    deps = [ "setupSecrets" ];
    text = ''
      echo "access-tokens = github.com=$(cat ${config.sops.secrets.github-token.path})" > /etc/nix/access-tokens.conf
      chmod 444 /etc/nix/access-tokens.conf
    '';
  };

  nix.settings.netrc-file = config.sops.secrets.netrc.path;
  nix.extraOptions = "!include /etc/nix/access-tokens.conf";

  nixpkgs = {
    config = {
      allowUnfree = true;
      cudaSupport = false;
      allowBroken = true;

      allowUnfreePredicate = pkg: builtins.elem (inputs.nixpkgs.lib.getName pkg) [ "terraform-1.9.6" ];
      permittedInsecurePackages = [
        "electron-19.1.9"
        "electron-39.8.10"
        "keybase-gui-6.6.3"
      ];
    };
    overlays = lib.attrValues self.overlays ++ [
      inputs.nixGL.overlay
    ];
  };

  nix = {
    nixPath = [ "nixpkgs=${flake.inputs.nixpkgs}" ]; # Enables use of `nix-shell -p ...` etc
    registry = {
      nixpkgs.flake = flake.inputs.nixpkgs; # Make `nix shell` etc use pinned nixpkgs
    };

    gc = {
      automatic = true;
      options = "--delete-older-than 7d";
    };

    settings = {
      fallback = true;
      # Both VM hosts give nix-daemon eight logical CPUs. Do deduplication
      # on a timer so it doesn't compete with builds and substitutions.
      auto-optimise-store = !clusterHost;
      cores = if clusterHost then 4 else 0;
      max-jobs = if clusterHost then 2 else "auto";
      http-connections = 25;
      max-substitution-jobs = if clusterHost then 8 else 40;
      sandbox = "relaxed";
      sandbox-fallback = lib.mkForce true;

      trusted-users = [
        "root"
        flake.config.me.username
        "@wheel"
      ];
      experimental-features = [
        "nix-command"
        "flakes"
        "auto-allocate-uids"
      ];
      substituters = cachesData.defaultUrlsFor "linux";
      trusted-substituters = cachesData.defaultUrlsFor "linux";
      trusted-public-keys = cachesData.defaultKeysFor "linux";
      extra-platforms =
        if pkgs.stdenv.hostPlatform.isDarwin then
          "aarch64-darwin x86_64-darwin"
        else if pkgs.stdenv.hostPlatform.system == "x86_64-linux" then
          "i686-linux" # build true-i686 derivations (steam 32-bit, perl IO-Tty) natively
        else
          "";
    };
  };
}
