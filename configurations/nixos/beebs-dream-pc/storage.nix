let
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
}
