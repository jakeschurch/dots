# Shared system options, imported by both NixOS and Darwin so home-manager modules
# can read osConfig.profiles.* on either platform.
{ lib, ... }:
{
  # 2026-11-13: allow first installation before enrolling a host's age key.
  options.profiles.nixCredentials.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Provision shared Nix netrc/access tokens via SOPS. Disable on a new host until its decryption identity is enrolled.";
  };

  options.profiles.desktop.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = "Enable desktop/graphics features (Hyprland, Steam, printing, Bitwarden GUI, etc.). Off by default so a host that forgets to set it gets a minimal server, not an accidental desktop.";
  };
}
