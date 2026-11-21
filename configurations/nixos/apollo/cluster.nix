{
  config,
  flake,
  lib,
  pkgs,
  utils,
  ...
}:
let
  clusterData = import ../../../modules/data/cluster.nix;
  k3sPkgs = flake.inputs.nixpkgs-k3s.legacyPackages.${pkgs.stdenv.hostPlatform.system};
  self = clusterData.hosts.apollo;
  # Host CPU isolation (margo-0u0.87). apollo is a Ryzen 9 5950X: CCD0 =
  # cores 0-7 + SMT siblings 16-23, CCD1 = cores 8-15 + 24-31 (one L3 per
  # CCD, one NUMA node). Only the etcd voters are pinned: two whole cores
  # each on CCD1. The workers float on every other thread, so the busiest
  # guests never land on etcd's cores and are no longer boxed into 8 threads
  # of CCD0 next to the desktop (worker-1: load 173 on 8 vCPU, 2026-11-11).
  etcdCpus = {
    k3s-server-1 = lib.range 8 9 ++ lib.range 24 25;
    k3s-server-2 = lib.range 10 11 ++ lib.range 26 27;
  };
  workerCpus = lib.subtractLists (lib.concatLists (lib.attrValues etcdCpus)) (lib.range 0 31);
  mayastorPlpDevice = "/dev/apollovg/mayastor-plp";
  mayastorPlpDeviceUnit = "${utils.escapeSystemdPath mayastorPlpDevice}.device";
  s4510Device = config.disko.devices.disk.s4510.device;
  peer = clusterData.hosts.artemis;
  microvmCompat = {
    disabledModules = [
      (flake.inputs.vmetal.inputs.microvm.outPath + "/nixos-modules/microvm/optimization.nix")
      (flake.inputs.vmetal.inputs.microvm.outPath + "/nixos-modules/microvm/mounts.nix")
    ];
    imports = [
      ./microvm-optimization.nix
      ./microvm-mounts.nix
      ({ config, pkgs, ... }: {
        # Cloud Hypervisor 54 requires the format even for the generated store disk.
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
  # Guest RAM budget (2026-11-11). Guest RAM is a shared memfd with no free
  # page reporting, so each guest ends up holding its whole allocation, and
  # since 2026-11-11 it cannot swap (system-microvm.slice MemorySwapMax=0
  # below). What is left of 125.7 GiB is the desktop's: at 78.7 GiB of guests
  # the host swapped ~39 GB (user.slice 17.5 GiB of it) and the desktop
  # stalled. 72 GiB of guests leaves ~26 GiB over the desktop's measured
  # ~20 GiB anon (2.9 resident + 17.5 swapped) and ~7 GiB of host overhead
  # (unreclaimable slab, VMM processes, services): the owner asked for 15-20
  # GiB of desktop headroom, and the rest is page cache for the VM images.
  # Raise a guest only by shrinking another, or move pods to artemis.
  # 2026-11-12 (margo-0u0.3): rebalance within 72 GiB, servers +4 GiB each
  # for k3s/etcd headroom (server-1 hit 93% of 12 GiB), workers -4 GiB each.
  assertions = [
    {
      assertion =
        lib.foldl' (total: vm: total + vm.mem) 0 (builtins.attrValues config.services.k3s-cluster.vms)
        <= 73728;
      message = "apollo guest RAM exceeds the 72 GiB budget; keep the desktop's headroom (no host swapping).";
    }
  ];

  services.microvm-host = {
    enable = true;
    network = {
      inherit (self) gateway subnet;
      externalInterface = self.nic;
      # apollo currently runs off wifi (same LAN IP) while the wired NIC is
      # unplugged. Declaring it here gets masquerade + eBGP input rules on
      # wlp6s0 without moving DHCP/jumbo-MTU off enp5s0, so plugging the cable
      # back in needs no config change. (2026-08-28)
      uplinkInterfaces = [ "wlp6s0" ];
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
    peerHosts.artemis.ssh = "-p ${toString peer.sshPort} jake@${peer.lanIp}";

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
    primary = true;
    # TODO(secrets): move to SOPS once vmetal services.k3s-cluster gains a
    # tokenFile option — current module only accepts an inline string.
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
      inherit (clusterData) firstServerIp clusterNodeCidrs;
      nodeCidr = self.subnet;
      hostId = "apollo";
    };

    inherit (clusterData) sshKeys;

    vms.k3s-server-1 = {
      extraModules = [ microvmCompat ];
      role = "server";
      ip = "192.168.100.10";
      mac = "02:00:00:00:00:10";
      initial = true;
      vsockCid = 10;
      readinessVsockPort = 9010;
      vcpu = 4; # bumped from 2: etcd raft consensus was hitting CPU scheduling jitter at 2 vCPU (2026-05-04)
      cpuSet = etcdCpus.k3s-server-1;
      # 12 -> 16 GiB (2026-11-12, margo-0u0.3): control-plane memory headroom.
      # Takes effect on this VM's next restart; see the host budget above.
      mem = 16384;
      # Dedicated zero-filled etcd image (vmetal docs/etcd-dedicated-disk.md).
      # Migration gate: on only after this server's db/ was copied to it
      # (2026-11-10). Leave on; turning it off is the rollback, and for this
      # cluster-init server only the copy-back rollback is valid.
      etcdDisk.enable = true;
      # 2026-11-19 (argocd-tag-updater-pkp.10): image moved from the 990 PRO's
      # microvms xfs (p4, shared with every VM disk) to apollovg/etcd on the
      # S4510 PLP SSD (host fio fdatasync 0.03ms vs 1.96ms). 4 GiB: snapshots
      # now live on the rancher volume (--etcd-snapshot-dir), leaving db + WAL
      # (~0.8 GB today, bbolt peak ~1 GB). The old 16 GiB image stays at
      # /var/lib/microvms/k3s-server-1/ as the rollback copy until removed.
      etcdDisk.sizeGiB = 4;
      etcdDisk.imagePath = "/var/lib/etcd-disks/k3s-server-1-etcd.img";
    };

    vms.k3s-server-2 = {
      extraModules = [ microvmCompat ];
      role = "server";
      ip = "192.168.100.11";
      mac = "02:00:00:00:00:11";
      vsockCid = 11;
      readinessVsockPort = 9011;
      vcpu = 3; # 4→3 (2026-06-28): 1 core freed for host; etcd floor is 2, 3 has headroom
      cpuSet = etcdCpus.k3s-server-2;
      # 12 -> 16 GiB (2026-11-12, margo-0u0.3), see server-1 and the host budget.
      mem = 16384;
      # Dedicated zero-filled etcd image (vmetal docs/etcd-dedicated-disk.md).
      # Migration gate: on only after this server's db/ was copied to it
      # (2026-11-10). Leave on; turning it off is the rollback.
      etcdDisk.enable = true;
      # 2026-11-19 (argocd-tag-updater-pkp.10): image moved from the 990 PRO's
      # microvms xfs (p4, shared with every VM disk) to apollovg/etcd on the
      # S4510 PLP SSD (host fio fdatasync 0.03ms vs 1.96ms). 4 GiB: snapshots
      # now live on the rancher volume (--etcd-snapshot-dir), leaving db + WAL
      # (~0.8 GB today, bbolt peak ~1 GB). The old 16 GiB image stays at
      # /var/lib/microvms/k3s-server-2/ as the rollback copy until removed.
      etcdDisk.sizeGiB = 4;
      etcdDisk.imagePath = "/var/lib/etcd-disks/k3s-server-2-etcd.img";
    };

    # k3s-server-3 moved to artemis as k3s-server-6 (2026-08-18).

    # 2026-07-14 rebuild: 3 workers → 2 BEEFY workers, mayastor on RAW BLOCK
    # only. img-on-btrfs pools are gone — the shared btrfs transaction between
    # mayastor writes and desktop fsyncs was the typing-freeze root cause. Each
    # worker passes ONE raw device through (virtio serial mayastor-sda,
    # autoCreate=false, SPDK owns/formats it): w1 = whole 860 EVO
    # (apollovg/mayastor-w1), w2 = nvme tail LV (nvmevg/mayastor-w2, see
    # disko-config.nix). repl=2 spans exactly these two nodes. VM system imgs
    # live on the dedicated xfs partition, also off btrfs.
    vms.k3s-worker-1 = {
      role = "agent";
      ip = "192.168.100.20";
      mac = "02:00:00:00:00:20";
      vsockCid = 20;
      readinessVsockPort = 9020;
      vcpu = 8; # 2-worker layout: 8 vcpu each (was 6/4/6 across 3 workers)
      cpuSet = workerCpus; # float, off the etcd cores
      # 28000 -> 24576 (2026-11-11, desktop headroom, see the budget
      # assertion at the top). Guest MemTotal-MemAvailable peaked at
      # 14.4 GiB (worker-1) / 15.4 GiB (worker-2) over the day before (local
      # Prometheus; Thanos was down); allocatable drops from
      # 23.3 to ~19.9 GiB (1Gi system + 256Mi kube reserved, 256Mi eviction,
      # 2Gi hugepages). Steady non-CI requests were 8.5 / 14.8 GiB; CI spills
      # here only after artemis, which gains 12 GiB in the same change.
      # 24 -> 20 GiB (2026-11-12, margo-0u0.3): fund server headroom within
      # 72 GiB. At 24 GiB, worker-1/2 allocatable is ~20.0 GiB and pod memory
      # requests are 14.3 GiB (71%); 24h peak pod working set is 11.8 / 13.4
      # GiB. At 20 GiB, allocatable is ~16.9 GiB: requests ~85%, peaks fit.
      # Takes effect on the VM's next restart.
      mem = 20480;
      disk = 100;
      extraLabels = [
        "workload=storage"
        "openebs.io/engine=mayastor"
      ];
      mayastorBlockDevice = "/dev/apollovg/mayastor-w1";
      # margo-0u0.110: static kubelet CPU manager, so the Guaranteed io-engine
      # gets 2 exclusive vCPUs for its SPDK reactors and no other pod shares
      # them (vmetal docs/ioengine-exclusive-cpus.md). Takes effect on the
      # VM's next restart; roll one worker at a time.
      cpuManagerPolicy = "static";
      podStoreGiB = 64; # nix-csi pod store (foundrybox-b20x.4)
      nixStoreOverlayGiB = 32; # CSI churn moves to pod store; delete old img on recreate
      extraModules = [
        microvmCompat
        { boot.kernelParams = [ "hugepages=1024" ]; }
      ];
    };

    vms.k3s-worker-2 = {
      role = "agent";
      ip = "192.168.100.21";
      mac = "02:00:00:00:00:21";
      vsockCid = 21;
      readinessVsockPort = 9021;
      vcpu = 8; # 2-worker layout: 8 vcpu each (was 6/4/6 across 3 workers)
      cpuSet = workerCpus; # float, off the etcd cores
      mem = 20480; # 24 -> 20 GiB (2026-11-12), see worker-1 for measured headroom
      disk = 100;
      dataDisk = 250;
      extraLabels = [
        "workload=storage"
        "openebs.io/engine=mayastor"
      ];
      mayastorBlockDevice = "/dev/nvmevg/mayastor-w2";
      cpuManagerPolicy = "static"; # margo-0u0.110, see worker-1
      podStoreGiB = 64; # nix-csi pod store (foundrybox-b20x.4)
      nixStoreOverlayGiB = 32; # CSI churn moves to pod store; delete old img on recreate
      extraModules = [
        microvmCompat
        { boot.kernelParams = [ "hugepages=1024" ]; }
        {
          # 2026-11-21: additional farm-store pool on the S4510 PLP SSD.
          # Append so existing positional guest mounts keep their disk order.
          # SPDK owns the LV: never create, format, or mount it on the host.
          microvm.volumes = lib.mkAfter [
            {
              image = mayastorPlpDevice;
              mountPoint = null;
              size = 0;
              imageType = "raw";
              autoCreate = false;
              serial = "mayastor-plp";
              direct = true;
            }
          ];
        }
      ];
      # GPU passthrough (vLLM) parked during 2-worker rebuild; re-add via
      # passthroughDevices = [{ bus = "pci"; path = "0000:0c:00.0"; }];
    };
  };

  # Tier-based rolling restarts enforced via systemd dependencies.
  # Workers restart first (drain workloads), non-initial servers next,
  # initial server (etcd bootstrap) last. Readiness gate is the guest's
  # microvm-readiness-signal.service connecting via vsock (port auto-wired
  # from services.k3s-cluster.vms.<name>.readinessVsockPort).
  microvm.vms = {
    # Rolling restart: DISTINCT priorities so a host rebuild restarts VMs one
    # tier at a time, each gated on the prior tier's vsock readiness
    # (microvm-readiness-signal → kubelet healthz). Same priority = parallel,
    # which bounced all workers at once (kyverno admission outage 2026-06-17),
    # and previously had server-2/server-3 sharing priority 1 — restarting two
    # etcd members simultaneously. Workers first, then etcd servers strictly
    # sequentially so etcd never loses two voters at once (apollo holds 2 of
    # 3 since 2026-11-11: both down = API down).
    k3s-worker-1 = {
      restartPriority = 0;
      restartTimeout = 300;
    };
    k3s-worker-2 = {
      restartPriority = 1;
      restartTimeout = 300;
    };
    k3s-server-2 = {
      restartPriority = 2;
      restartTimeout = 300;
    };
    k3s-server-1 = {
      restartPriority = 3;
      restartTimeout = 300;
    };
  };

  # Host CPU isolation (margo-0u0.87; replaces the CPUAffinity pins of
  # foundrybox-oh4q.4). The cpusets are services.k3s-cluster.vms.<name>.cpuSet
  # above (AllowedCPUs=, see etcdCpus); the system-microvm and virtiofsd slice
  # weights (CPUWeight/IOWeight 1000) come from vmetal's k3s-cluster module.
  # etcd's CPUs are kept off the workers only: the desktop (user.slice) and
  # the rest of the host may still run on CPUs 8-11/24-27. Fencing them off
  # everything would take a quarter of the desktop's 32 threads for two
  # guests that idle most of the time; under contention the CPU weights (VMs
  # 1000 vs user.slice 50 and batch work 50) put etcd first. IO no longer
  # does since 2026-11-11 (user.slice IOWeight 1000, see systemd.slices).
  systemd.services = {
    # IOWeight=1000 (workers keep the default 100): etcd voters get a 10:1 IO
    # edge over the workers. Only enforced because iocost is on for nvme0n1
    # (storage.nix); applies on daemon-reload.
    #
    # OOMScoreAdjust=-500 (2026-11-11, owner): guests cannot swap
    # (system-microvm.slice MemorySwapMax=0), so a real host overcommit
    # OOM-kills a whole VM. Make that a worker, never an etcd voter (apollo
    # holds 2 of 3). Set at exec: takes effect on the VM's next start (live:
    # choom -n -500 -p <cloud-hypervisor pid>).
    "microvm@k3s-server-1".serviceConfig = {
      IOWeight = 1000;
      OOMScoreAdjust = -500;
    };
    # The etcd image lives on the S4510 LV (disko apollovg/etcd). Without the
    # mount, etcd-disk-prepare would zero-fill a fresh image into the empty
    # mountpoint on the root fs and the guard would refuse k3s; fail the
    # start instead.
    "microvm@k3s-server-1".unitConfig.RequiresMountsFor = [ "/var/lib/etcd-disks" ];
    "microvm@k3s-server-2".serviceConfig = {
      IOWeight = 1000;
      OOMScoreAdjust = -500;
    };
    # The etcd image lives on the S4510 LV (disko apollovg/etcd). Without the
    # mount, etcd-disk-prepare would zero-fill a fresh image into the empty
    # mountpoint on the root fs and the guard would refuse k3s; fail the
    # start instead.
    "microvm@k3s-server-2".unitConfig.RequiresMountsFor = [ "/var/lib/etcd-disks" ];
    # 2026-11-21: worker-2's new farm pool shares the S4510 with etcd.
    # io.max on the PHYSICAL by-id device accounts for DM/LVM remapped IO;
    # only this VM's S4510 traffic is capped, not its existing NVMe pool or
    # either etcd VM. No iocost/BFQ dependency (unlike io.weight).
    # Conservative mixed-IO ceiling: 350 MB/s total (100 read + 250 write),
    # 5000 IOPS per direction. This is headroom, not a latency guarantee:
    # validate server-1/2 WAL fsync p99 under reseed load; stop above 10ms.
    "microvm@k3s-worker-2" = {
      requires = [ mayastorPlpDeviceUnit ];
      after = [ mayastorPlpDeviceUnit ];
      serviceConfig = {
        IOAccounting = true;
        IOReadBandwidthMax = "${s4510Device} 100M";
        IOWriteBandwidthMax = "${s4510Device} 250M";
        IOReadIOPSMax = "${s4510Device} 5000";
        IOWriteIOPSMax = "${s4510Device} 5000";
      };
    };
    # Host batch work yields to the VMs and the desktop, CPU and IO
    # (margo-0u0.87). The hourly backup's weights sit with it in storage.nix.
    nix-daemon.serviceConfig = {
      CPUWeight = 50;
      IOWeight = 50;
      # Builds (the daemon and its build children) stay on CCD1's non-etcd
      # threads: off the etcd cores (8-11,24-27) and off CCD0, where the
      # desktop and most worker time land. apollo has no VM-free threads
      # (workers float on everything but etcd's cores); SCHED_IDLE below lets
      # a worker vCPU preempt a build here at once. (margo-0u0.87)
      AllowedCPUs = "12-15,28-31";
    };
  };
  # CPUWeight only divides contended CPU time; it does not stop a vCPU thread
  # that wakes up from queueing behind a running build thread on the same CPU.
  # After the 2026-11-11 switch, apollo workers still saw 11-37% steal
  # with nix-daemon at 6.5 cores. SCHED_IDLE builds are preempted as soon as
  # anything else wants the CPU, so builds only use otherwise idle time.
  nix.daemonCPUSchedPolicy = "idle";
  nix.daemonIOSchedClass = "idle";

  # CPU and IO priority of the VMs over user sessions (2026-11-01). Local
  # builds, test runs and games run in user.slice and starved the VMs:
  # worker-1 showed 0.29 CPU steal per vCPU and an apollo stall took JetStream
  # quorum down at 15:58 UTC. cpu.weight and io.weight (iocost is on for
  # nvme0n1, see storage.nix) only divide contended capacity between siblings:
  # at the root, system.slice and user.slice both default to 100, so the VM
  # slices' weight inside system.slice alone leaves the VMs at half of a
  # contended machine at best. user.slice yields CPU (drop-in: the unit file
  # is systemd's own). Idle machines are unaffected; weights apply only under
  # contention, on daemon-reload, no VM restart.
  #
  # IO reversed 2026-11-11 (owner, desktop responsiveness): user.slice
  # IOWeight 50 -> 1000, so under contention on nvme0n1 the desktop gets ~10:1
  # over system.slice (100), which holds every VM. Set live via set-property
  # the same day, but that runtime drop-in (50-IOWeight.conf) sorted before
  # this file's overrides.conf and never took effect (io.weight stayed 50):
  # this switch is the first time 1000 applies. Watch etcd: the server-1/2
  # etcd images are on nvme0n1p4, the same device as /home and swap, and
  # apollo holds 2 of the 3 etcd voters. Roll back to 50 here if etcd commit
  # latency regresses under desktop IO.
  systemd.slices = {
    user = {
      overrideStrategy = "asDropin";
      sliceConfig = {
        CPUWeight = 50;
        IOWeight = 1000;
      };
    };
    # Guest RAM is a shared memfd (shmem): swapping it out stalls the guest
    # kernel on a page fault it cannot see, and with no free page reporting
    # the host never gets it back anyway. ~30 GB of VM memory sat in swap on
    # 2026-11-11 (server-2 alone 5.9 GB). Set live that day, persisted here.
    # vmetal sets this slice's CPU/IO weights; this only adds the swap cap.
    # Existing swap entries stay until the guest touches them or the VM
    # restarts. Consequence: VM memory must fit in RAM next to the desktop,
    # which is what the worker sizes above are budgeted for.
    system-microvm.sliceConfig.MemorySwapMax = 0;
  };

  # NAT for microVM external network access
  networking.nat.externalInterface = self.nic;

  networking.nameservers = [
    "1.1.1.1#one.one.one.one"
    "1.0.0.1#one.one.one.one"
  ];

  services.resolved = {
    enable = true;
    settings = {
      Resolve = {
        MulticastDNS = "no"; # because of avahi
        DNSSEC = "allow-downgrade";
        Domains = [ "~." ];
        FallbackDNS = [
          "1.1.1.1#one.one.one.one"
          "1.0.0.1#one.one.one.one"
        ];
        DNSOverTLS = "opportunistic";
      };
    };
  };
}
