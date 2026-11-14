{ lib, ... }:
let
  # TODO(first boot): replace with the SATA SSD's unique whole-disk by-id.
  bootDevice = "/dev/disk/by-id/ata-TODO_R720_BOOT_SSD_SERIAL";

  # TODO(first boot): enumerate EVERY intended SAS HDD by WWN/serial; this is
  # the MINIMUM four-member RAID6 example, NOT a discovered bay/disk count.
  # Replace/extend this list after lsblk + smartctl + physical bay mapping.
  # Do not include the boot SSD, a USB installer, partitions, or multipath aliases.
  bulkDevices = [
    "/dev/disk/by-id/wwn-TODO_R720_HDD_01"
    "/dev/disk/by-id/wwn-TODO_R720_HDD_02"
    "/dev/disk/by-id/wwn-TODO_R720_HDD_03"
    "/dev/disk/by-id/wwn-TODO_R720_HDD_04"
  ];
  bulkDisk = device: {
    type = "disk";
    inherit device;
    content = {
      type = "gpt";
      partitions.bulk = {
        size = "100%";
        type = "FD00";
        content = {
          type = "mdraid";
          name = "bulk";
        };
      };
    };
  };
in
{
  # 2026-11-13: mdraid6 + XFS fits the repo's Linux block-device/XFS cold
  # storage pattern (artemis uses LVM passed to XFS guests). Dual parity is
  # useful with aged SAS drives and long rebuilds; XFS suits large cold objects,
  # restic packs and Thanos blocks. Avoid a new out-of-tree ZFS/kernel pin and
  # Btrfs RAID5/6. XFS does NOT checksum file data: restic/Garage integrity and
  # independent off-host copies still matter. RAID is not a backup.
  # Usable capacity is ~(N-2)*smallest member, not the bead's unverified 40TB.
  # H310 MUST expose individual disks in IT mode; never create a PERC RAID VD.
  assertions = [
    {
      assertion = builtins.length bulkDevices >= 4;
      message = "R720 bulk RAID6 requires at least four inventoried HDDs.";
    }
    {
      assertion =
        builtins.length (lib.unique (bulkDevices ++ [ bootDevice ])) == builtins.length bulkDevices + 1;
      message = "R720 boot SSD and bulk HDD paths must be distinct; also check resolved WWNs for aliases.";
    }
  ];

  disko.devices = {
    disk = {
      boot = {
        type = "disk";
        device = bootDevice;
        content = {
          type = "gpt";
          partitions = {
            ESP = {
              priority = 1;
              size = "1G";
              type = "EF00";
              content = {
                type = "filesystem";
                format = "vfat";
                mountpoint = "/boot";
                mountOptions = [ "umask=0077" ];
              };
            };
            root = {
              size = "100%";
              content = {
                type = "filesystem";
                format = "ext4";
                mountpoint = "/";
                mountOptions = [ "noatime" ];
              };
            };
          };
        };
      };
    }
    // lib.listToAttrs (
      lib.imap1 (index: device: lib.nameValuePair "bulk-${toString index}" (bulkDisk device)) bulkDevices
    );
    mdadm.bulk = {
      type = "mdadm";
      level = 6;
      metadata = "1.2";
      # No --assume-clean: mdadm must initialize parity on the actual disks.
      content = {
        type = "filesystem";
        format = "xfs";
        mountpoint = "/srv/bulk";
        mountOptions = [ "noatime" ];
      };
    };
  };
}
