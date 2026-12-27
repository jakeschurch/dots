{
  lib,
  pkgs,
  config,
  ...
}:
let
  cachesData = import ../../../modules/data/caches.nix;
  apolloCaches = cachesData.defaultFor "linux";
  homeBackup = config.services.restic.backups.home;
  restic = lib.getExe homeBackup.package;
  retention = "--keep-hourly 24 --keep-daily 14 --keep-weekly 8 --keep-monthly 6";
  # 2026-11-12: collect earlier and leave room below MemoryHigh for file cache.
  # Go's limit is soft; the first nightly run must confirm the working set fits.
  resticEnvironment = {
    GOGC = "25";
    GOMEMLIMIT = "4GiB";
    GOMAXPROCS = "2";
  };
  resticResources = {
    Nice = 19;
    CPUWeight = 20;
    CPUSchedulingPolicy = "idle";
    IOSchedulingClass = "idle";
    IOWeight = 10;
    IOReadBandwidthMax = "/dev/nvme0n1 100M";
    IOReadIOPSMax = "/dev/nvme0n1 2000";
    IOWriteBandwidthMax = "/dev/nvme0n1 50M";
    MemoryHigh = "6G";
    MemoryMax = "10G";
  };
in
{
  nix.settings.substituters = lib.mkForce (cachesData.urls apolloCaches);
  nix.settings.trusted-substituters = lib.mkForce (cachesData.urls apolloCaches);
  nix.settings.trusted-public-keys = lib.mkForce (cachesData.keys apolloCaches);

  # Restic starts at 03:00 and Sunday's prune at 04:00. Order catch-up
  # jobs too, so GC waits when either service is still starting.
  nix.gc.dates = "06:15";
  systemd.services.nix-gc.after = [
    "restic-backups-home.service"
    "restic-prune-home.service"
  ];
  nix.optimise = {
    automatic = true;
    dates = [ "Wed *-*-* 07:15:00" ];
    persistent = false;
  };
  systemd.services.nix-optimise.after = [ "nix-gc.service" ];

  # Btrfs uses nodiscard. VM images also need TRIM inside the guest.
  services.fstrim.enable = true;

  # Backstop for btrfs commit stalls: if a transaction commit ever overruns
  # again, journald's fsync/ftruncate can block for minutes. The default 3min
  # service watchdog then SIGABRTs journald, dumping a core and losing the log
  # window — the collateral damage that produced 138 coredumps here. Raising the
  # watchdog to 6min lets journald ride out a slow commit instead of aborting.
  # Monitor max_commit_ms in /sys/fs/btrfs/<uuid>/commit_stats. Commits
  # previously exceeded 250s during GC and snapshot churn.
  systemd.services.systemd-journald.serviceConfig.WatchdogSec = "6min";

  # Disabled after another 990 PRO controller failure during the 2026-10-14
  # scrub, despite the 300M/s limit. The APST workaround in boot.nix first
  # became active after that failure; its effectiveness is still unproven.
  # Keep the schedule and limit for a future supervised re-enable.
  services.btrfs.autoScrub = {
    enable = false;
    interval = "Wed *-*-* 03:30:00";
    limit = "300M";
    fileSystems = [ "/" ];
  };

  # Git runs this before the first Mix build in a linked Foundrybox checkout.
  home-manager.users.jake.imports = [
    ({ lib, ... }: {
      home.activation.foundryBuildHook = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        hook="$HOME/Projects/foundrybox/.git/hooks/post-checkout"
        if [[ -d "$(dirname "$hook")" && ! -e "$hook" && ! -L "$hook" ]]; then
          run ln -s "$HOME/.dots/configurations/nixos/apollo/foundry-post-checkout.sh" "$hook"
        fi
      '';
    })
  ];

  # btrbk = fast LOCAL rollback snapshots on nvme only.
  # Cross-disk backup is handled by restic → /mnt/snapshots-backup (see below).
  services.btrbk = {
    instances.btrbk = {
      onCalendar = "0/5:00";
      settings = {
        snapshot_preserve_min = "5h";
        snapshot_preserve = "48h 7d 4w 3m";
        volume."/" = {
          snapshot_dir = "/.snapshots";
          subvolume = {
            "/home/jake" = { };
          };
        };
      };
    };
  };

  # Cross-disk backup: file-level, deduplicated, compressed, encrypted.
  # Backs up /home/jake to sdb, excluding regenerable/large caches so the
  # precious set (~40-60 GiB) fits the 112 GiB disk with room to spare.
  sops.secrets."restic-home-password" = {
    sopsFile = ../../../secrets/restic.yaml;
    owner = "root";
    mode = "0400";
  };

  services.restic.backups.home = {
    repository = "/mnt/snapshots-backup/restic";
    passwordFile = config.sops.secrets."restic-home-password".path;
    initialize = true;
    paths = [ "/home/jake" ];
    exclude = [
      "/home/jake/.cache"
      "/home/jake/.local/share/Steam"
      "/home/jake/.local/share/comfyui"
      "/home/jake/.npm"
      "/home/jake/.local/share/pnpm"
      "/home/jake/go/pkg"
      "/home/jake/.cargo/registry"
      "/home/jake/Projects/**/.claude/worktrees"
      "/home/jake/Projects/dots-worktrees"
      "/home/jake/.config/google-chrome*"
      "**/node_modules"
      "**/_build"
      "**/target"
      "**/.direnv"
      "**/result*"
    ];
    # A persistent weekly prune may still hold the repository after downtime.
    extraBackupArgs = [ "--retry-lock 6h" ];
    timerConfig = {
      OnCalendar = "*-*-* 03:00:00";
      Persistent = true;
      RandomizedDelaySec = "5m";
    };
    # 2026-11-12: NixOS pruneOpts always invokes forget --prune. Append a
    # forget-only command instead, preserving retention after successful backup.
    pruneOpts = [ ];
  };

  # restic shares nvme0n1 with the k3s system images. kyber ignores
  # IOSchedulingClass, so the bandwidth/IOPS caps (blk-throttle) and IOWeight
  # (iocost, below) are what actually bound it; CPU idle/nice also apply.
  systemd.services.restic-backups-home = {
    environment = resticEnvironment;
    serviceConfig = resticResources // {
      ExecStart = lib.mkAfter [ "${restic} forget --retry-lock 6h ${retention}" ];
    };
  };

  systemd.services.restic-prune-home = {
    description = "Weekly prune of the home restic repository";
    # If Sunday's backup runs past 04:00, wait for it (without starting it).
    after = [ "restic-backups-home.service" ];
    environment = resticEnvironment // {
      RESTIC_REPOSITORY = homeBackup.repository;
      RESTIC_PASSWORD_FILE = homeBackup.passwordFile;
      RESTIC_CACHE_DIR = "/var/cache/restic-backups-home";
    };
    serviceConfig = resticResources // {
      Type = "oneshot";
      ExecStart = "${restic} prune --retry-lock 6h";
      CacheDirectory = "restic-backups-home";
      CacheDirectoryMode = "0700";
      PrivateTmp = true;
    };
  };

  systemd.timers.restic-prune-home = {
    description = "Prune home backups on Sunday at 04:00 local time";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "Sun *-*-* 04:00:00";
      Persistent = true;
      RandomizedDelaySec = "5m";
    };
  };

  # blk-iocost on nvme0n1 (259:0) so cgroup IOWeight is honoured under kyber
  # (bfq would collapse blk-mq parallelism; see 1ba042^ for the original).
  # vrate floor min=25 keeps a saturated device from throttling everyone to 1%.
  # Live off-switch: echo "259:0 enable=0" > /sys/fs/cgroup/io.cost.qos
  systemd.services.iocost-nvme = {
    description = "Enable blk-iocost QoS on nvme0n1";
    wantedBy = [ "multi-user.target" ];
    after = [ "local-fs.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = pkgs.writeShellScript "iocost-nvme" ''
        set -eu
        dev=$(cat /sys/block/nvme0n1/dev)
        echo "$dev ctrl=user model=linear \
          rbps=6000000000 rseqiops=900000 rrandiops=750000 \
          wbps=5500000000 wseqiops=850000 wrandiops=700000" \
          > /sys/fs/cgroup/io.cost.model
        echo "$dev enable=1 ctrl=user rpct=95.00 rlat=5000 wpct=95.00 wlat=5000 min=25.00 max=10000.00" \
          > /sys/fs/cgroup/io.cost.qos
      '';
      ExecStop = pkgs.writeShellScript "iocost-nvme-off" ''
        echo "$(cat /sys/block/nvme0n1/dev) enable=0" > /sys/fs/cgroup/io.cost.qos
      '';
    };
  };

  # Monthly balance to consolidate sparse chunks; idle I/O so it doesn't interfere
  systemd.services.btrfs-balance = {
    description = "Btrfs balance";
    after = [ "local-fs.target" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.btrfs-progs}/bin/btrfs balance start -dusage=85 -musage=85 /";
      IOSchedulingClass = "idle";
      CPUSchedulingPolicy = "idle";
      Nice = 19;
    };
  };

  systemd.timers.btrfs-balance = {
    description = "Monthly Btrfs balance";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "monthly";
      Persistent = true;
      RandomizedDelaySec = "1h";
    };
  };
}
