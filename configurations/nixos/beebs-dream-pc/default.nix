{
  config,
  flake,
  lib,
  ...
}:
let
  preferencesEnrolled = false; # Enable after enrolling the installed host key in SOPS.
  volume = name: {
    device = "/dev/disk/by-uuid/b803aa5c-d27b-424f-b107-aa20944b1c77";
    fsType = "btrfs";
    options = [
      "subvol=${name}"
      "compress=zstd:1"
    ];
  };
in
{
  imports = [
    flake.self.nixosModules.mouse-desktop
    flake.inputs.sops-nix.nixosModules.sops
  ];
  profiles.noctalia.enable = true;
  profiles.plasma.enable = true;
  sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
  sops.secrets.desktop-preferences = lib.mkIf preferencesEnrolled {
    sopsFile = ../../../secrets/desktop-preferences.yaml;
  };
  sops.templates.desktop-preferences-credentials = lib.mkIf preferencesEnrolled {
    content = "https://lauren:${config.sops.placeholder.desktop-preferences}@git.jakeschurch.com/lauren/desktop-preferences.git\n";
    owner = "lauren";
    mode = "0400";
  };
  profiles.mouseDesktop.preferences = lib.mkIf preferencesEnrolled {
    user = "lauren";
    credentialFile = config.sops.templates.desktop-preferences-credentials.path;
  };

  nixpkgs.hostPlatform = "x86_64-linux";
  nixpkgs.config.allowUnfree = true;
  networking.hostName = "beebs-dream-pc";
  time.timeZone = "America/New_York";
  system.stateVersion = "26.11";
  boot = {
    initrd.availableKernelModules = [
      "vmd"
      "nvme"
      "xhci_pci"
      "usb_storage"
      "usbhid"
      "sd_mod"
    ];
    loader = {
      efi.efiSysMountPoint = "/boot/efi";
      grub = {
        enable = true;
        device = "nodev";
        efiSupport = true;
        configurationLimit = 5;
      };
    };
  };
  fileSystems = {
    "/" = volume "nixos-root";
    "/home" = volume "nixos-home";
    "/nix" = volume "nixos-store";
    "/boot/efi" = {
      device = "/dev/disk/by-uuid/ECD7-92BC";
      fsType = "vfat";
      options = [ "umask=0077" ];
    };
  };
  services.snapper.configs.home = {
    SUBVOLUME = "/home";
    TIMELINE_CREATE = true;
    TIMELINE_CLEANUP = true;
    TIMELINE_MIN_AGE = 3600;
    TIMELINE_LIMIT_HOURLY = 5;
    TIMELINE_LIMIT_DAILY = 7;
    TIMELINE_LIMIT_WEEKLY = 2;
    TIMELINE_LIMIT_MONTHLY = 1;
    TIMELINE_LIMIT_QUARTERLY = 0;
    TIMELINE_LIMIT_YEARLY = 0;
    NUMBER_CLEANUP = true;
    NUMBER_MIN_AGE = 3600;
    NUMBER_LIMIT = 50;
    NUMBER_LIMIT_IMPORTANT = 10;
    EMPTY_PRE_POST_CLEANUP = true;
  };
  zramSwap.enable = true;
  hardware = {
    enableRedistributableFirmware = true;
    cpu.intel.updateMicrocode = true;
    nvidia = {
      open = true;
      modesetting.enable = true;
      powerManagement.enable = true;
      package = config.boot.kernelPackages.nvidiaPackages.stable;
    };
  };
  services.xserver.videoDrivers = [ "nvidia" ];
  users.groups.lauren.gid = 1000;
  users.users = {
    lauren = {
      isNormalUser = true;
      uid = 1000;
      group = "lauren";
      extraGroups = [
        "networkmanager"
        "lp"
      ];
    };
    jake = {
      isNormalUser = true;
      uid = 1100;
      extraGroups = [ "wheel" ];
      openssh.authorizedKeys.keyFiles = [ ./admin.pub ];
    };
  };
  security.sudo.wheelNeedsPassword = false;
  services.openssh = {
    enable = true;
    openFirewall = false;
    ports = [ 22222 ];
    settings = {
      AllowUsers = [ "jake" ];
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };
  networking.firewall.extraCommands = ''
    iptables -A nixos-fw -s ${flake.self.deploy.nodes.apollo.hostname}/32 -p tcp --dport 22222 -j nixos-fw-accept
  '';
  nix.settings.trusted-users = [
    "root"
    "jake"
  ];
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
}
