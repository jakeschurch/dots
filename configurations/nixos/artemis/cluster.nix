{
  config,
  flake,
  lib,
  pkgs,
  utils,
  ...
}:
let
  mayastorPlpDevice = "/dev/artemisvg/mayastor-plp";
  mayastorPlpDeviceUnit = "${utils.escapeSystemdPath mayastorPlpDevice}.device";
  plpNvme = config.disko.devices.disk.plp.device;
  clusterData = import ../../../modules/data/cluster.nix;
  k3sPkgs = flake.inputs.nixpkgs-k3s.legacyPackages.${pkgs.stdenv.hostPlatform.system};
  self = clusterData.hosts.artemis;
  peer = clusterData.hosts.apollo;
  # Host CPU isolation (margo-0u0.87). artemis is an EPYC 7702P, NPS1: 16 L3
  # groups (CCXs) of 4 cores; group g = cores 4g..4g+3 plus their SMT siblings
  # 64+4g..64+4g+3 (lscpu -e=CPU,CORE,CACHE, 2026-11-11). Every VM gets whole
  # groups, so no guest shares an L3 or an SMT pair with another, and group 0
  # (CPU 0: housekeeping, IRQs, virtiofsd, nix-daemon) stays the host's.
  # Layout since 2026-11-11 (server-5/6 removed, margo-0u0.115): group 1
  # server-4, 3-7 worker-4, 2+8-11 worker-5, 12-15 worker-6. worker-4/6 sit
  # inside one NPS2 half (cores 0-31 / 32-63); worker-5 straddles (group 2 is
  # in the low half). 5+5+4+1 groups cannot all fit one half each (low half has
  # 6 free groups after server-4), and the host runs NPS1 (one NUMA node), so
  # the straddle costs locality only, not a remote-memory penalty.
  l3Groups = lib.concatMap (
    g: lib.range (4 * g) (4 * g + 3) ++ lib.range (64 + 4 * g) (64 + 4 * g + 3)
  );
  # Large workers (55 GiB, 32-40 vCPU since 2026-11-11): 200 pods leaves
  # address headroom within each existing /24 PodCIDR. Servers stay at 80.
  largeWorkerCapacity = {
    services.k3s.extraFlags = [ "--kubelet-arg=--max-pods=200" ];
    # The live rollout uses a kubelet drop-in to avoid a second VM reboot.
    # On the next boot this flag owns the setting; remove the bridge file.
    systemd.tmpfiles.rules = [
      "r /var/lib/rancher/k3s/agent/etc/kubelet.conf.d/99-ramday-max-pods.conf - - - -"
    ];
  };
  microvmCompat = {
    disabledModules = [
      (flake.inputs.vmetal.inputs.microvm.outPath + "/nixos-modules/microvm/optimization.nix")
      (flake.inputs.vmetal.inputs.microvm.outPath + "/nixos-modules/microvm/mounts.nix")
    ];
    imports = [
      ../apollo/microvm-optimization.nix
      ../apollo/microvm-mounts.nix
      ({ config, pkgs, ... }: {
        # Cloud Hypervisor 54 requires the generated store disk's format.
        microvm.cloud-hypervisor.package =
          (pkgs.writeShellScriptBin "cloud-hypervisor" ''
            args=("$@")
            for i in "''${!args[@]}"; do
              case "''${args[$i]}" in
                *image_type=*) ;;
                *path=/nix/store/*-microvm-store-disk.*) args[$i]="image_type=raw,''${args[$i]}" ;;
              esac
            done
            exec ${config.microvm.vmHostPackages.cloud-hypervisor}/bin/cloud-hypervisor "''${args[@]}"
          '').overrideAttrs
            (_: {
              inherit (config.microvm.vmHostPackages.cloud-hypervisor) version;
            });
      })
    ];
    _module.args.microvmSource = flake.inputs.vmetal.inputs.microvm.outPath;
  };
in
{
  # 188.5 GiB usable (MemTotal 197669332 kB, 2026-11-11). Guest RAM is a
  # shared memfd with no free page reporting, so every guest eventually pins
  # its whole allocation on the host (server-4: 9.7G resident + 2.5G swapped
  # of 12G). Budget against allocation, not live MemAvailable. Owner target
  # (2026-11-11): >= 8 GiB of real MemAvailable once the guests are full.
  # The host itself holds ~4 GiB that never shows as available (kernel,
  # unreclaimable slab, VMM processes; measured 2026-11-12), so the
  # unallocated floor is 11.5 GiB: 188.5 - 11.5 = 177 GiB = 181248 MiB for
  # guests; allocated 12 + 3x55 = 177 GiB. Less than that means less page
  # cache for the single 980 PRO and, past it, host swap (or, with
  # MemorySwapMax=0, an OOM-killed VM).
  assertions = [
    {
      assertion =
        lib.foldl' (total: vm: total + vm.mem) 0 (builtins.attrValues config.services.k3s-cluster.vms)
        <= 181248;
      message = "Artemis guest RAM exceeds the 177 GiB budget; keep >= 11.5 GiB unallocated (~8 GiB real MemAvailable after host overhead).";
    }
  ];

  services.microvm-host = {
    enable = true;
    network = {
      inherit (self) gateway subnet;
      externalInterface = self.nic;
      inherit (clusterData) vip;
      bgp = {
        enable = true;
        inherit (self) asn;
        localAsn = self.asn;
        inherit (clusterData.bgp) peerAsn ciliumPeerAsn;
        peerSubnet = self.subnet;
        ciliumPeerSubnet = self.subnet;
        peers = [
          { inherit (peer) lanIp asn; }
        ];
        lanInterface = self.nic;
        noMasqueradeCidrs = [
          peer.subnet
          "10.42.0.0/16"
        ];
        extraPeerSubnets = [ peer.subnet ];
        # Advertise the API VIP /32 to the UDM (AS64511) so external clients get
        # ECMP/failover across hosts instead of a static pin to apollo. (2026-06-24)
        inherit (clusterData.bgp) upstreamPeers;
      };
      vxlan = {
        enable = false;
        local = self.lanIp;
        remotes = [ peer.lanIp ];
      };
    };
  };

  services.k3s-cluster = {
    enable = true;

    # The other physical host, so `k3s-upgrade-roll` can serialize a control-
    # plane roll across BOTH hosts — etcd quorum spans them, and this module
    # only ever sees its own VMs. sshd refuses root on both hosts, so this is
    # an unprivileged target and the remote systemctl goes through sudo.
    peerHosts.apollo.ssh = "-p ${toString peer.sshPort} jake@${peer.lanIp}";

    # UPGRADE WINDOW (k3s 1.35 -> 1.37, opened 2026-09-21). With this true a
    # single switch bounces every changed VM on this host at once: on artemis
    # that is three of five etcd voters, on apollo both Mayastor replica
    # holders. False lets `nixos-rebuild switch` stage the new closures and
    # leaves every restart to `k3s-upgrade-roll`, which goes one node at a
    # time and gates on etcd + DiskPool health. Set back to true (or delete
    # the line) once the cluster is on its target version.
    restartVmsOnSwitch = false;

    # Kubernetes version for every VM in this cluster, from the narrow
    # nixpkgs-k3s input rather than the flake-wide nixpkgs — k3s has to move
    # one minor at a time on its own schedule (see the input's comment).
    # Bumping this stages the new k3s; nothing moves until k3s-upgrade-roll
    # restarts the VMs one at a time.
    k3sPackage = k3sPkgs.k3s_1_37;
    # Not the bootstrap host — no cluster-init, no gateway/dns assertions
    primary = false;
    token = "my-cluster-token-12345";
    inherit (clusterData) vip;
    bgp = {
      enable = true;
      inherit (self) asn;
      inherit (clusterData.bgp) peerAsn;
      extraHostPeers = [
        {
          address = peer.gateway;
          inherit (peer) asn;
        }
      ];
    };

    embeddedRegistry = {
      enable = true;
      mirrors = clusterData.registryMirrors;
    };

    argocd = {
      enable = true;
      targetRevision = "v1";
      path = "vmetal/apps";
    };

    cilium.hubble = {
      enable = false;
      ui = false;
    };

    cilium.bgp.enable = true;

    cilium.lbVip = {
      enable = true;
      # {ip, name} per server: name is emitted as the Endpoints nodeName so the
      # eTP=Local VIP Service can resolve endpoint locality (see k3s-node.nix).
      servers = clusterData.lbVipServers;
    };

    network = {
      inherit (self) prefix gateway dns;
      inherit (clusterData) firstServerIp clusterNodeCidrs; # firstServerIp: apollo's initial server — unchanged
      nodeCidr = self.subnet;
      hostId = "artemis";
    };

    inherit (clusterData) sshKeys;

    # Non-initial server: the only artemis etcd voter (margo-0u0.115, 2026-11-11).
    # etcd is 3 members: server-1/2 on apollo + this one. artemis's consumer
    # 980 PRO fsyncs at 71-77ms vs apollo's 23ms, so the commit majority stays
    # on apollo. server-5/6 were removed from etcd and deleted here; an apollo
    # reboot now takes the API down (2 of 3 voters), an artemis reboot does not.
    vms.k3s-server-4 = {
      extraModules = [ microvmCompat ];
      role = "server";
      ip = "192.168.101.13";
      mac = "02:00:00:00:00:13";
      vsockCid = 13;
      readinessVsockPort = 9013;
      # 6 vCPU: 4 ran load ~9.5 (>2x oversubscribed) post-12G bump; host
      # has 128 cores, plenty of headroom.
      vcpu = 6;
      cpuSet = l3Groups [ 1 ]; # one L3 group: 8 threads for 6 vCPUs
      # 12G: 8G wedged repeatedly under the ~5G k3s server monolith +
      # workload (full thrash 2026-06-12/13 even after kube-reserved+zram).
      mem = 12288;
      disk = 40;
      # ext4 p4, fully preallocated: worker sparse growth can't ENOSPC etcd.
      rancherImagePath = "/var/lib/microvms/k3s-server-4/k3s-server-4-rancher.img";
      nixStoreOverlayGiB = 8;
      etcdDisk = {
        enable = true;
        device = "/dev/artemisvg/etcd";
        sizeGiB = 24;
      };
    };

    # =========================================================================
    # MOCK (foundrybox-6j1j): worker-4/5/6 become Garage storage nodes.
    #   - coldStorageDevice: LVM LV on the 8TB HDD (VG coldvg, one LV per worker)
    #     passed through as virtio-blk -> guest mounts /var/lib/rancher/openebs-cold ->
    #     openebs cold-hdd localpv-hostpath -> Garage cold DATA tier.
    #   - mayastorPoolGiB: small NVMe pool for the WARM metadata tier (Garage
    #     LMDB metadata must stay fast/reliable — worker-6 LMDB corruption
    #     2026-06-23 when it landed on the wrong disk). DiskPool CR per node
    #     added in vmetal openebs.nix (pool-worker-4/5/6).
    #   - NO workload=storage label: the nix-csi-go builder nodeAffinity requires
    #     `workload DoesNotExist` (builders run on mayastor nodes that are NOT
    #     storage-workload). Labeling these workers workload=storage left ZERO
    #     builder-eligible nodes -> builders Pending -> NixMounts unresolved ->
    #     cluster-wide ContainerCreating cascade (2026-07-10). Garage runs here
    #     fine without the label (mayastor engine label is enough). No taint
    #     either (these are also kata session hosts, foundrybox-51kk).
    # =========================================================================
    vms.k3s-worker-4 = {
      role = "agent";
      ip = "192.168.101.23";
      mac = "02:00:00:00:00:23";
      vsockCid = 23;
      readinessVsockPort = 9023;
      # vCPU = threads of its whole L3 groups (margo-0u0.87: never more vCPUs
      # than threads). 32→40 on 2026-11-11: group 3 (freed by server-5/6)
      # joins groups 4-7. Guest vCPUs total 6+40+40+32 = 118 on the 120
      # threads of groups 1-15; group 0 stays the host's. Takes effect on the
      # VM's next restart. The static CPU manager refuses a cpu_manager_state
      # written for 32 CPUs, so delete it before that restart (see the
      # rebalance runbook / the vmetal guard).
      vcpu = 40;
      cpuSet = l3Groups (lib.range 3 7);
      # 44→55 GiB (2026-11-11, owner): (188.5 - 11.5 GiB unallocated floor
      # - 12 GiB server-4) / 3 = 55 GiB per worker (assertion above).
      mem = 56320;
      disk = 200;
      rancherImagePath = "/microvm-disks/k3s-worker-4/k3s-worker-4-rancher.img";
      mayastorPoolGiB = 16; # warm metadata pool (NVMe)
      coldStorageDevice = "/dev/coldvg/cold-w4"; # cold data (HDD LV)
      podStoreGiB = 64; # nix-csi pod store (foundrybox-b20x.4)
      nixStoreOverlayGiB = 32; # CSI churn moves to pod store; delete old img on recreate
      extraLabels = [ "openebs.io/engine=mayastor" ];
      # margo-0u0.110: static kubelet CPU manager, so the Guaranteed io-engine
      # gets 2 exclusive vCPUs for its SPDK reactors and no other pod shares
      # them (vmetal docs/ioengine-exclusive-cpus.md). Takes effect on the
      # VM's next restart; roll one worker at a time.
      cpuManagerPolicy = "static";
      extraModules = [
        microvmCompat
        largeWorkerCapacity
        { boot.kernelParams = [ "hugepages=1024" ]; }
      ];
    };

    vms.k3s-worker-5 = {
      role = "agent";
      ip = "192.168.101.24";
      mac = "02:00:00:00:00:24";
      vsockCid = 24;
      readinessVsockPort = 9024;
      vcpu = 40; # 32→40: group 2 (freed by server-5/6) + 8-11, see worker-4
      cpuSet = l3Groups ([ 2 ] ++ lib.range 8 11);
      mem = 56320; # 44→55 GiB, see worker-4
      disk = 200;
      rancherImagePath = "/microvm-disks/k3s-worker-5/k3s-worker-5-rancher.img";
      mayastorPoolGiB = 16; # warm metadata pool (NVMe)
      # Bulk Mayastor pool on p5 (foundrybox-dgxp1.52.1.3): Apollo's two raw
      # pools ran 97-98% full with zero free VG extents while p5 Btrfs had
      # ~828 GiB available. One fully preallocated NOCOW image, created or
      # re-validated by mayastor-bulk-prepare-k3s-worker-5 (microvm@
      # ExecStartPre, 35% free floor) and attached sparse=off. Budget
      # 2026-10-20: p5 avail 889.19e9 B - 343.60e9 B = 545.59e9 B (43% of the
      # fs); 295.70e9 B (23%) even if every existing p5 image fills. worker-5
      # only: worker-4/6 carry the warm replicas of Foundry PG -7/-1, so their
      # restart is the riskier attach. Takes effect on the next single,
      # gated restart of this VM (restartVmsOnSwitch = false above).
      mayastorBulkImagePath = "/microvm-disks/k3s-worker-5/k3s-worker-5-mayastor-bulk.img";
      mayastorBulkImageGiB = 320;
      mayastorBlockDevice = mayastorPlpDevice;
      coldStorageDevice = "/dev/coldvg/cold-w5"; # cold data (HDD LV)
      podStoreGiB = 64; # nix-csi pod store (foundrybox-b20x.4)
      nixStoreOverlayGiB = 32; # CSI churn moves to pod store; delete old img on recreate
      extraLabels = [ "openebs.io/engine=mayastor" ];
      cpuManagerPolicy = "static"; # margo-0u0.110, see worker-4
      extraModules = [
        microvmCompat
        largeWorkerCapacity
        ({ lib, ... }: {
          boot.kernelParams = [ "hugepages=1024" ];
          # 2026-11-07: swappiness=10 favored disk-backed cache reclaim over
          # zram, repeatedly faulting containerd's metadata DB during CI churn.
          # Keep this measured adjustment scoped to worker-5.
          boot.kernel.sysctl."vm.swappiness" = lib.mkForce 60;
        })
      ];
    };

    vms.k3s-worker-6 = {
      role = "agent";
      ip = "192.168.101.25";
      mac = "02:00:00:00:00:25";
      vsockCid = 25;
      readinessVsockPort = 9025;
      vcpu = 32; # unchanged: four groups, see worker-4
      cpuSet = l3Groups (lib.range 12 15);
      mem = 56320; # 44→55 GiB, see worker-4
      disk = 200;
      rancherImagePath = "/microvm-disks/k3s-worker-6/k3s-worker-6-rancher.img";
      mayastorPoolGiB = 16; # warm metadata pool (NVMe)
      coldStorageDevice = "/dev/coldvg/cold-w6"; # cold data (HDD LV)
      podStoreGiB = 64; # nix-csi pod store (foundrybox-b20x.4)
      nixStoreOverlayGiB = 32; # CSI churn moves to pod store; delete old img on recreate
      extraLabels = [ "openebs.io/engine=mayastor" ];
      cpuManagerPolicy = "static"; # margo-0u0.110, see worker-4
      extraModules = [
        microvmCompat
        largeWorkerCapacity
        { boot.kernelParams = [ "hugepages=1024" ]; }
      ];
    };
  };

  microvm.vms = {
    # Rolling restart: DISTINCT priorities so a host rebuild restarts VMs one
    # tier at a time, each gated on the prior tier's vsock readiness
    # (microvm-readiness-signal → kubelet healthz). Same priority = parallel,
    # which bounced all workers at once (kyverno admission outage 2026-06-17).
    # Workers first (no etcd impact), then the etcd server. artemis holds 1 of
    # 3 voters since 2026-11-11 (margo-0u0.115), so a full host reboot here
    # keeps quorum on apollo.
    k3s-worker-4 = {
      restartPriority = 0;
      restartTimeout = 300;
    };
    k3s-worker-5 = {
      restartPriority = 1;
      restartTimeout = 300;
    };
    k3s-worker-6 = {
      restartPriority = 2;
      restartTimeout = 300;
    };
    k3s-server-4 = {
      restartPriority = 3;
      restartTimeout = 300;
    };
  };

  # Host CPU isolation (margo-0u0.87; replaces the CPUAffinity pins of
  # foundrybox-oh4q.4, which were not L3-aligned and gave each 34-vCPU worker
  # 28 threads). The cpusets are services.k3s-cluster.vms.<name>.cpuSet above
  # (AllowedCPUs=, whole L3 groups via l3Groups); the system-microvm and
  # virtiofsd slice weights (CPUWeight/IOWeight 1000) come from vmetal's
  # k3s-cluster module. Nothing else is fenced: host units may run anywhere
  # and yield by weight, and L3 group 0 is left to them.
  systemd.services = {
    # Limit worker-5 IO on the physical device it shares with etcd.
    "microvm@k3s-worker-5" = {
      requires = [ mayastorPlpDeviceUnit ];
      after = [ mayastorPlpDeviceUnit ];
      serviceConfig = {
        IOAccounting = true;
        IOReadBandwidthMax = "${plpNvme} 100M";
        IOWriteBandwidthMax = "${plpNvme} 250M";
        IOReadIOPSMax = "${plpNvme} 5000";
        IOWriteIOPSMax = "${plpNvme} 5000";
      };
    };

    # IOWeight=1000 (workers keep the default 100): the etcd voter gets a 10:1 IO
    # edge over the workers on the shared 980 PRO. Only enforced because
    # iocost is on for nvme0n1 (storage.nix); applies on daemon-reload.
    #
    # OOMScoreAdjust=-500 (2026-11-11, owner): guests cannot swap
    # (MemorySwapMax=0 below), so a real host overcommit OOM-kills a whole
    # VM. Make that a worker (default 0, and the biggest), never the etcd
    # voter. Set at exec: takes effect on the VM's next start (live:
    # choom -n -500 -p <cloud-hypervisor pid>).
    "microvm@k3s-server-4".serviceConfig = {
      IOWeight = 1000;
      OOMScoreAdjust = -500;
    };
    # Host batch work yields to the VMs, CPU and IO (margo-0u0.87). artemis
    # runs no restic; btrbk's snapshots are cheap metadata operations.
    nix-daemon.serviceConfig = {
      CPUWeight = 50;
      IOWeight = 50;
      # Builds (the daemon and its build children) stay on L3 group 0, the
      # only threads no VM is allowed on (l3Groups [ 0 ]). (margo-0u0.87)
      AllowedCPUs = "0-3,64-67";
      # Memory fence (margo-0u0.127): the daemon was the only host unit with
      # MemoryMax=infinity. Guests pin 177 of 188.5 GiB and cannot swap
      # (MemorySwapMax=0 below), so ~7 GiB of real host MemAvailable is all
      # a local build has; past it a build OOM-kills a worker VM. MemoryHigh
      # throttles and reclaims the build first; MemoryMax is the hard stop
      # that kills the build (nix-daemon's cgroup), not a VM. 5/6 GiB leaves
      # >= 1 GiB for the rest of the host. Applies live on switch.
      MemoryHigh = "5G";
      MemoryMax = "6G";
    };
  };
  # Builds run SCHED_IDLE, so they only use CPU time that no vCPU wants (see
  # apollo/cluster.nix): weights divide contended time but do not stop a
  # waking vCPU from queueing behind a running build thread.
  nix.daemonCPUSchedPolicy = "idle";
  nix.daemonIOSchedClass = "idle";

  # The VMs over interactive use, mirroring apollo (2026-11-01, unchanged):
  # at the root, system.slice and user.slice both default to 100; user.slice
  # yields (drop-in: the unit file is systemd's own). artemis is headless, but
  # ssh sessions and ad-hoc builds/benchmarks land there. Idle machines are
  # unaffected; weights apply only under contention, on daemon-reload, no VM
  # restart.
  systemd.slices = {
    user = {
      overrideStrategy = "asDropin";
      sliceConfig = {
        CPUWeight = 50;
        IOWeight = 50;
      };
    };
    # No guest RAM in swap (2026-11-11, owner; same as apollo). Guest RAM is a
    # shared memfd: swapping it stalls the guest kernel on faults it cannot
    # see (server-4, the etcd voter, had 2.3-2.5 GB swapped). Trade-off: a
    # real host overcommit now OOM-kills a VM instead of degrading silently;
    # the guest budget assertion above keeps ~8 GiB real headroom, and
    # OOMScoreAdjust on microvm@k3s-server-4 makes the victim a worker. The
    # host keeps its swap device for host processes. Applies live on switch
    # (memory.swap.max=0); pages already swapped stay until touched.
    # vmetal sets this slice's CPU/IO weights; this only adds the swap cap.
    system-microvm.sliceConfig.MemorySwapMax = 0;
  };

  networking.nat.externalInterface = self.nic;

  networking.nameservers = [
    "1.1.1.1#one.one.one.one"
    "1.0.0.1#one.one.one.one"
  ];

  services.resolved = {
    enable = true;
    settings.Resolve = {
      DNSSEC = "allow-downgrade";
      Domains = [ "~." ];
      FallbackDNS = [
        "1.1.1.1#one.one.one.one"
        "1.0.0.1#one.one.one.one"
      ];
      DNSOverTLS = "opportunistic";
    };
  };
}
