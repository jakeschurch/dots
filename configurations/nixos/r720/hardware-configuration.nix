{
  config,
  lib,
  modulesPath,
  ...
}:
{
  # DRAFT generic R720 profile, not output from nixos-generate-config.
  # TODO(first boot): compare with a generated scan; retain disko's mounts.
  imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];
  boot.initrd.availableKernelModules = [
    "ahci"
    "mpt2sas" # PERC H310 IT / LSI SAS2008, verify with lspci -nnk.
    "ehci_pci"
    "xhci_pci"
    "usb_storage"
    "usbhid"
    "sd_mod"
  ];
  boot.kernelModules = [ "kvm-intel" ];
  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  hardware.enableRedistributableFirmware = true;
  hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
  # No filesystem UUIDs here: disko owns all filesystem and RAID declarations.
  # RAM/CPU counts, NUMA and SSD power-loss protection remain unverified;
  # no VM allocations or CPU isolation until margo-0u0.160's design gate.
}
