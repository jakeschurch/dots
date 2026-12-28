{ config, pkgs, ... }:
{
  powerManagement.cpuFreqGovernor = "performance";

  # The KVM drops HDMI and briefly reports no EDID. Keep the LG connected across switches.
  hardware.display = {
    edid.packages = [
      (pkgs.runCommandLocal "lg-smart-wqhd-edid" { } ''
        install -Dm444 ${./lg-smart-wqhd.bin} "$out/lib/firmware/edid/lg-smart-wqhd.bin"
      '')
    ];
    outputs.HDMI-A-1 = {
      mode = "e";
      edid = "lg-smart-wqhd.bin";
    };
  };

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
    extraPackages = with pkgs; [
      # NVIDIA Vulkan support
      vulkan-loader
    ];

    # Also need 32-bit packages for Steam games
    extraPackages32 = with pkgs.pkgsi686Linux; [
      vulkan-loader
      libva
    ];
  };

  hardware.nvidia = {
    # Modesetting is required.
    modesetting.enable = true;

    powerManagement.enable = true;

    # Fine-grained power management. Turns off GPU when not in use.
    # Experimental and only works on modern Nvidia GPUs (Turing or newer).
    powerManagement.finegrained = false;

    # Use the NVidia open source kernel module (not to be confused with the
    # independent third-party "nouveau" open source driver).
    open = true;

    # Enable the Nvidia settings menu, accessible via `nvidia-settings`.
    nvidiaSettings = true;

    # Persistence daemon keeps driver state resident (replaces `nvidia-smi -pm 1`,
    # which is a no-op on the open kernel module).
    nvidiaPersistenced = true;

    package = config.boot.kernelPackages.nvidiaPackages.production;
  };

  services.xserver.videoDrivers = [ "nvidia" ];
}
