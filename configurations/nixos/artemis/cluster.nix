{
  config,
  flake,
  lib,
  pkgs,
  ...
}:
let
  clusterData = import ../../../modules/data/cluster.nix;
  k3sPkgs = flake.inputs.nixpkgs-k3s.legacyPackages.${pkgs.stdenv.hostPlatform.system};
  self = clusterData.hosts.artemis;
  peer = clusterData.hosts.apollo;
  # 2026-11-09: large workers have44GiB/34vCPU;200 pods leaves
  # address headroom within each existing /24 PodCIDR. Servers stay at80.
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
  # 2026-11-09 RAM upgrade: 188.5 GiB usable, with 20.5 GiB retained
  # for host services and filesystem cache. CPU scheduling remains shared.
  assertions = [
    {
      assertion =
        lib.foldl' (total: vm: total + vm.mem) 0 (builtins.attrValues config.services.k3s-cluster.vms)
        <= 172032;
      message = "Artemis guest RAM exceeds the 168 GiB budget; preserve host memory headroom.";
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

    # Non-initial server — expands etcd quorum from 3 → 5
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
      # 12G: 8G wedged repeatedly under the ~5G k3s server monolith +
      # workload (full thrash 2026-06-12/13 even after kube-reserved+zram).
      mem = 12288;
      disk = 40;
      # ext4 p4, fully preallocated: worker sparse growth can't ENOSPC etcd.
      rancherImagePath = "/var/lib/microvms/k3s-server-4/k3s-server-4-rancher.img";
      nixStoreOverlayGiB = 8;
      # Dedicated zero-filled etcd image (vmetal docs/etcd-dedicated-disk.md).
      # Migration gate, OFF: the 2026-11-10 attempt stopped before the VM
      # stop/copy (apollo NVMe-oF stalls during the pre-stop soak). The
      # formatted, still-empty k3s-server-4-etcd.img stays on disk; flip this
      # on again at runbook step 2 when retrying.
      etcdDisk.enable = false;
    };

    vms.k3s-server-5 = {
      extraModules = [ microvmCompat ];
      role = "server";
      ip = "192.168.101.14";
      mac = "02:00:00:00:00:14";
      vsockCid = 14;
      readinessVsockPort = 9014;
      # 6 vCPU: 4 ran load ~9.5 (>2x oversubscribed) post-12G bump; host
      # has 128 cores, plenty of headroom.
      vcpu = 6;
      # 12G: 8G wedged repeatedly under the ~5G k3s server monolith +
      # workload (full thrash 2026-06-12/13 even after kube-reserved+zram).
      mem = 12288;
      disk = 40;
      # ext4 p4, fully preallocated (same as server-4): btrfs p5 discard=async
      # added fsync latency for etcd.
      rancherImagePath = "/var/lib/microvms/k3s-server-5/k3s-server-5-rancher.img";
      nixStoreOverlayGiB = 8;
    };

    # Moved from apollo (was k3s-server-3) 2026-08-18 — etcd majority off the desktop.
    vms.k3s-server-6 = {
      extraModules = [ microvmCompat ];
      role = "server";
      ip = "192.168.101.15";
      mac = "02:00:00:00:00:15";
      vsockCid = 15;
      readinessVsockPort = 9015;
      vcpu = 6;
      mem = 12288;
      disk = 40;
      # ext4 p4, fully preallocated (same as server-4): btrfs p5 discard=async
      # added fsync latency for etcd.
      rancherImagePath = "/var/lib/microvms/k3s-server-6/k3s-server-6-rancher.img";
      nixStoreOverlayGiB = 8;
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
      vcpu = 34;
      # 2026-11-09: RAM day funds 44 GiB per worker while retaining
      # 20.5 GiB host headroom. 34 vCPUs share the host scheduler;
      # total guest vCPUs are 120 on 128 SMT threads, without pinning.
      mem = 45056;
      disk = 200;
      rancherImagePath = "/microvm-disks/k3s-worker-4/k3s-worker-4-rancher.img";
      mayastorPoolGiB = 16; # warm metadata pool (NVMe)
      coldStorageDevice = "/dev/coldvg/cold-w4"; # cold data (HDD LV)
      podStoreGiB = 64; # nix-csi pod store (foundrybox-b20x.4)
      nixStoreOverlayGiB = 32; # CSI churn moves to pod store; delete old img on recreate
      extraLabels = [ "openebs.io/engine=mayastor" ];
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
      vcpu = 34;
      # 2026-11-09: RAM day funds 44 GiB per worker while retaining
      # 20.5 GiB host headroom. 34 vCPUs share the host scheduler;
      # total guest vCPUs are 120 on 128 SMT threads, without pinning.
      mem = 45056;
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
      coldStorageDevice = "/dev/coldvg/cold-w5"; # cold data (HDD LV)
      podStoreGiB = 64; # nix-csi pod store (foundrybox-b20x.4)
      nixStoreOverlayGiB = 32; # CSI churn moves to pod store; delete old img on recreate
      extraLabels = [ "openebs.io/engine=mayastor" ];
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
      vcpu = 34;
      # 2026-11-09: RAM day funds 44 GiB per worker while retaining
      # 20.5 GiB host headroom. 34 vCPUs share the host scheduler;
      # total guest vCPUs are 120 on 128 SMT threads, without pinning.
      mem = 45056;
      disk = 200;
      rancherImagePath = "/microvm-disks/k3s-worker-6/k3s-worker-6-rancher.img";
      mayastorPoolGiB = 16; # warm metadata pool (NVMe)
      coldStorageDevice = "/dev/coldvg/cold-w6"; # cold data (HDD LV)
      podStoreGiB = 64; # nix-csi pod store (foundrybox-b20x.4)
      nixStoreOverlayGiB = 32; # CSI churn moves to pod store; delete old img on recreate
      extraLabels = [ "openebs.io/engine=mayastor" ];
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
    # Workers first (no etcd impact), then etcd servers sequentially so the
    # 5-member quorum never loses two at once. artemis holds 3 of 5 as of
    # 2026-08-18 — a full host reboot here drops quorum.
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
    k3s-server-5 = {
      restartPriority = 4;
      restartTimeout = 300;
    };
    k3s-server-6 = {
      restartPriority = 5;
      restartTimeout = 300;
    };
  };

  # CPU affinity pinning (foundrybox-oh4q.4). Confine each guest's
  # cloud-hypervisor process to a DISJOINT set of WHOLE physical cores so the
  # host scheduler stops migrating vCPU threads across guests and no two guests
  # share an SMT pair. artemis has 64 physical cores; the SMT sibling of core N
  # is thread N+64. Sets are NPS2-boundary-aware (node0=cores 0-31,
  # node1=cores 32-63) so they upgrade cleanly if NPS2 is ever enabled.
  systemd.services = {
    "microvm@k3s-worker-4".serviceConfig.CPUAffinity = "0-13 64-77";
    "microvm@k3s-worker-5".serviceConfig.CPUAffinity = "14-27 78-91";
    "microvm@k3s-worker-6".serviceConfig.CPUAffinity = "32-45 96-109";
    # IOWeight=1000 (workers keep the default 100): etcd voters get a 10:1 IO
    # edge over the workers on the shared 980 PRO. Only enforced because
    # iocost is on for nvme0n1 (storage.nix); applies on daemon-reload.
    "microvm@k3s-server-4".serviceConfig = {
      CPUAffinity = "28-30 92-94";
      IOWeight = 1000;
    };
    "microvm@k3s-server-5".serviceConfig = {
      CPUAffinity = "46-48 110-112";
      IOWeight = 1000;
    };
    "microvm@k3s-server-6".serviceConfig = {
      CPUAffinity = "49-51 113-115";
      IOWeight = 1000;
    };
  };

  # CPU and IO priority of the VMs over everything else, mirroring apollo
  # (apollo/cluster.nix, 2026-11-01). Weights only divide contended capacity
  # between siblings, so the per-VM IOWeight above needs the parents too:
  #  - root: system.slice and user.slice both default to 100; user.slice
  #    yields (drop-in: the unit file is systemd's own). artemis is headless,
  #    but ssh sessions and ad-hoc builds/benchmarks land there.
  #  - system.slice: system-microvm.slice outweighs nix-daemon, btrbk, scrub
  #    and the rest, and so does virtiofsd's slice. "-" is escaped in slice
  #    names, so system-microvm\x2dvirtiofsd.slice is a sibling, not a child,
  #    of system-microvm.slice; it serves the guests' /nix/store, /etc/ssh and
  #    age keys and so is in their IO path.
  #  - inside system-microvm.slice, the per-VM IOWeight above gives the etcd
  #    servers their 10:1 edge over the workers.
  # Idle machines are unaffected; weights apply only under contention. Slice
  # weights apply on daemon-reload, no VM restart.
  systemd.slices = {
    user = {
      overrideStrategy = "asDropin";
      sliceConfig = {
        CPUWeight = 50;
        IOWeight = 50;
      };
    };
    system-microvm.sliceConfig = {
      CPUWeight = 1000;
      IOWeight = 1000;
    };
    "system-microvm\\x2dvirtiofsd".sliceConfig = {
      CPUWeight = 1000;
      IOWeight = 1000;
    };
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
