{
  disko.devices = {
    disk = {
      main = {
        type = "disk";
        # 2026-11-19: serial was S7K6NU0Y613BB5L (typo, path never existed);
        # host mounts use partlabels so boot was unaffected.
        device = "/dev/disk/by-id/nvme-Samsung_SSD_990_PRO_4TB_S7KGNU0Y613885L_1";
        content = {
          type = "gpt";
          partitions = {
            ESP = {
              priority = 1;
              size = "5G";
              type = "EF00";
              content = {
                type = "filesystem";
                format = "vfat";
                mountpoint = "/boot";
                extraArgs = [
                  "-nEFI"
                  "-F32"
                ];
              };
            };
            swap = {
              size = "128G";
              content = {
                type = "swap";
              };
            };
            root = {
              size = "2000G";
              content = {
                mountpoint = "/partition-root";
                type = "btrfs";
                extraArgs = [
                  "-f"
                  # Add metadata duplication for better corruption resistance
                  "-m"
                  "dup"
                  "-d"
                  "single"
                ];
                # One option set for every subvolume: compress/commit are
                # filesystem-wide on btrfs (first mount wins), so per-subvol
                # variation was cosmetic and misleading. space_cache=v2 dropped
                # (kernel default since 5.15).
                #
                # discard=async removed: it queued freed extents into the commit
                # path, and under this box's delete-heavy load (nix-gc mass store
                # deletes, hourly btrbk snapshot rotation) that inflated btrfs
                # transaction commits to 250s+ — long enough to block journald's
                # fsync/ftruncate past its 3min watchdog (138 coredumps). TRIM is
                # now handled solely by the weekly services.fstrim batch (see
                # storage.nix), which keeps trims out of the commit critical path.
                subvolumes =
                  let
                    btrfsMountOptions = [
                      "compress=zstd"
                      "noatime"
                      "commit=30"
                    ];
                  in
                  {
                    "/" = {
                      mountpoint = "/";
                      mountOptions = btrfsMountOptions;
                    };
                    "/var/log" = {
                      mountpoint = "/var/log";
                      mountOptions = btrfsMountOptions;
                    };
                    "/home" = {
                      mountpoint = "/home";
                      mountOptions = btrfsMountOptions;
                    };
                    "/home/jake" = {
                      mountpoint = "/home/jake";
                      mountOptions = btrfsMountOptions;
                    };
                    "/nix" = {
                      mountpoint = "/nix";
                      mountOptions = btrfsMountOptions;
                    };
                    "/.snapshots" = {
                      mountpoint = "/.snapshots";
                      mountOptions = btrfsMountOptions;
                    };
                  };
              };
            };
            # VM system images (root overlays, rancher/data disks). xfs: no
            # CoW, no shared-FS commit coupling with the desktop, classic VM
            # image filesystem. microvm.nix auto-creates imgs as plain files.
            vms = {
              size = "750G";
              content = {
                type = "filesystem";
                format = "xfs";
                mountpoint = "/var/lib/microvms";
                mountOptions = [ "noatime" ];
                extraArgs = [
                  "-L"
                  "microvms"
                ];
              };
            };
            # Raw mayastor pool for k3s-worker-2 (SPDK owns it, no host fs) —
            # nvme sibling of the 860 EVO apollovg/mayastor-w1 pattern below.
            pool = {
              size = "846G";
              content = {
                type = "lvm_pv";
                vg = "nvmevg";
              };
            };
          };
        };
      };
      # SNAPSHOTS / restic-backup disk (btrfs) — the PNY CS1311 120G. Pinned by
      # by-id: the raw /dev/sdb letter is UNSAFE. The kernel reassigned sd
      # letters (2026-07-09 the reclaimed 860 EVO became /dev/sdb), so /dev/sdb
      # now resolves to the MAYASTOR disk, not this one — a disko format on the
      # old path would btrfs-wipe the mayastor pool. by-id keeps this pointed at
      # the real PNY (snapshots data untouched). Attr name kept as "sdb".
      sdb = {
        type = "disk";
        device = "/dev/disk/by-id/ata-PNY_CS1311_120GB_SSD_PNY36162191600105DAB";
        content = {
          type = "gpt";
          partitions = {
            snapshots-metadata = {
              size = "100%";
              content = {
                type = "filesystem";
                format = "btrfs";
                mountpoint = "/mnt/snapshots-backup";
                mountOptions = [
                  "noatime"
                  "compress=zstd"
                  "space_cache=v2"
                  "nofail"
                ];
                extraArgs = [
                  "-L"
                  "snapshots-metadata"
                ];
              };
            };
          };
        };
      };
      # Intel D3-S4510 1.92TB (SSDSC2KB019T8), enterprise SATA with power-loss
      # protection, added 2026-11-19 (argocd-tag-updater-pkp.10). Also holds
      # apollovg/etcd (below). Joins apollovg; mayastor-w1 is pvmoved off the
      # worn 860 EVO onto it online, so worker-1's passthrough path (/dev/apollovg/mayastor-w1) and its
      # DiskPool never change. Used drive (49.8k h, 86% life, 0 bad sectors,
      # PLP cap test passing). Partitioned by hand, not by the disko CLI:
      # sgdisk -n1:1MiB:0 -t1:8E00 -c1:disk-s4510-apollopv, so the partlabel
      # matches what disko would generate.
      s4510 = {
        type = "disk";
        device = "/dev/disk/by-id/ata-INTEL_SSDSC2KB019T8_PHYF9276016G1P9DGN";
        content = {
          type = "gpt";
          partitions.apollopv = {
            size = "100%";
            content = {
              type = "lvm_pv";
              vg = "apollovg";
            };
          };
        };
      };
      # Samsung 860 EVO 1TB (S4FMNE0M906739Z) left apollovg 2026-11-19: pvmove
      # to the S4510 completed, then vgreduce + pvremove. Worn (Wear_Leveling
      # 24), no PLP. Its existing partition now holds beebs-backup (Btrfs).
      # Keep it outside Disko and unmounted between manual Restic sessions.
    };
    # Warm mayastor pool (foundrybox-6j1j), on the S4510 since 2026-11-19 (was
    # the 860 EVO). One RAW LV — no content/filesystem: it's passed through to
    # k3s-worker-1 as virtio-blk and mayastor owns the block device (SPDK
    # lvstore) + formats it itself. 2026-11-21: worker-2 gets a separate 450G
    # raw farm-store LV; ~397G remains free after etcd and this allocation.
    # Existing hosts need a one-time lvcreate, never a whole-disk disko run.
    # Grow later without repo churn: vgextend apollovg <new-pv> + lvextend.
    lvm_vg.apollovg = {
      type = "lvm_vg";
      lvs.mayastor-w1 = {
        # 2026-11-21: preserve the original 238466 x 4MiB extents (931.5GiB).
        # 100%FREE would consume the reserved headroom on a fresh install.
        size = "953864M";
      };
      lvs.mayastor-plp = {
        size = "450G";
      };
      # 2026-11-19: k3s-server-1/2 etcd disk images (cluster.nix etcdDisk.
      # imagePath), on the S4510 for power-loss-protected fsyncs. Created by
      # hand right after mayastor-w1 (part1 PE 238466-240897, 2432 x 4 MiB):
      # lvcreate -n etcd -l 2432 apollovg <part1>:238466-240897, then
      # mkfs.xfs -L etcd-disks. Holds two 4 GiB zero-filled images plus the
      # 10% free that etcd-disk-prepare insists on. nofail: a missing S4510
      # must not stop the host booting; microvm@k3s-server-{1,2} require
      # this mount, so the servers fail to start instead.
      lvs.etcd = {
        size = "9728M";
        content = {
          type = "filesystem";
          format = "xfs";
          mountpoint = "/var/lib/etcd-disks";
          mountOptions = [
            "noatime"
            "nofail"
          ];
          extraArgs = [
            "-L"
            "etcd-disks"
          ];
        };
      };
    };
    # Raw mayastor pool for k3s-worker-2 on the nvme tail (p5). Same pattern:
    # no content/filesystem — passed through as virtio-blk, SPDK formats it.
    lvm_vg.nvmevg = {
      type = "lvm_vg";
      lvs.mayastor-w2 = {
        size = "100%FREE";
      };
    };
  };
  # Activate both VGs at boot before the workers open their raw LVs.
  services.lvm.enable = true;
  # 2026-11-19: pvmove needs the dm-mirror target and LVM does not modprobe
  # it ("Required device-mapper target(s) not detected in your kernel").
  # Load it at boot so moving a pool LV between PVs works without a manual step.
  boot.kernelModules = [ "dm_mirror" ];
}
