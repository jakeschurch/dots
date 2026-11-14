{ lib, ... }:
{
  # 2026-11-13: Xeon E5 v1/v2 (Sandy/Ivy Bridge), headless. No AVX2/v3
  # scheduling claim; do not inherit apollo/artemis's modern CPU features.
  nix.settings.system-features = lib.mkForce [
    "nixos-test"
    "benchmark"
    "kvm"
  ];
  # Limit incidental local builds; this is not a CI builder enrollment.
  nix.settings.max-jobs = lib.mkForce 2;
  nix.settings.cores = lib.mkForce 2;

  # TODO(first boot): confirm UEFI mode in iDRAC/BIOS and boot the rescue ISO
  # in UEFI mode. Shared boot.nix supplies systemd-boot + the ESP at /boot.
  boot.loader.efi.canTouchEfiVariables = lib.mkForce false;
}
