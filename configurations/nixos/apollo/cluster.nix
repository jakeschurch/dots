{
  config,
  flake,
  lib,
  pkgs,
  utils,
  ...
}:
let
  openebsVoter = import ../../../modules/nixos/openebs-voter.nix;
  clusterData = import ../../../modules/data/cluster.nix;
  k3sPkgs = flake.inputs.nixpkgs-k3s.legacyPackages.${pkgs.stdenv.hostPlatform.system};
  self = clusterData.hosts.apollo;
  # Keep both SMT siblings together. Host cores 0-4 and 13-15 include
  # core 15, where a worker vCPU previously stalled SATA completions.
  cores = first: last: lib.range first last ++ lib.range (first + 16) (last + 16);
  mayastorPlpDevice = "/dev/apollovg/mayastor-plp";
  mayastorPlpDeviceUnit = "${utils.escapeSystemdPath mayastorPlpDevice}.device";
  s4510Device = config.disko.devices.disk.s4510.device;
  s4510DeviceUnit = "${utils.escapeSystemdPath s4510Device}.device";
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
  imports = [
    ../../../modules/nixos/shared/vm-cpu-partitions.nix
    (openebsVoter {
      vg = "apollovg";
      worker = 2;
      voter = 0;
      claim = "pvc-d6988ac9-29b4-4668-991c-745de2fc467f";
      memberId = "df54898d3b4a1323";
      uuid = "66831590-c6a7-4123-89dd-6ca3e6823ce3";
    })
    (openebsVoter {
      vg = "apollovg";
      worker = 1;
      voter = 1;
      claim = "pvc-fc255ef8-c08b-43da-a575-0f9a6a2672bd";
      memberId = "6f5be5a5cdec82d9";
      uuid = "bcc1947d-a91a-46a6-aeac-8dfb257acadd";
    })
    (openebsVoter {
      vg = "apollovg";
      worker = 1;
      voter = 2;
      claim = "pvc-d4152cf6-742f-4fc2-abf9-5575c787b2f0";
      memberId = "799d284f4d21d454";
      uuid = "c83f3896-ed0d-4d77-bc12-645c5615b730";
    })
  ];

  # Keep at least 32 GiB of the host's measured 125.7 GiB outside the guests.
  assertions = [
    {
      assertion =
        lib.foldl' (total: vm: total + vm.mem) 0 (builtins.attrValues config.services.k3s-cluster.vms)
        <= 95952;
      message = "Apollo guest RAM must leave at least 32 GiB for the host.";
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

    # Roll guests individually with k3s-upgrade-roll. Restarting both Artemis
    # voters together would take down the Kubernetes API.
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
      vcpu = 4; # bumped from 2: etcd raft consensus was hitting CPU scheduling jitter at 2 vCPU (2026-05-04)
      cpuSet = cores 8 9;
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

    # 2026-07-14 rebuild: 3 workers → 2 BEEFY workers, mayastor on RAW BLOCK
    # only. img-on-btrfs pools are gone — the shared btrfs transaction between
    # mayastor writes and desktop fsyncs was the typing-freeze root cause. Each
    # worker passes ONE raw device through (virtio serial mayastor-sda,
    # autoCreate=false, SPDK owns/formats it): w1 = whole 860 EVO
    # (apollovg/mayastor-w1), w2 = nvme tail LV (nvmevg/mayastor-w2, see
    # disko-config.nix). repl=2 spans exactly these two nodes. VM system imgs
    # live on the dedicated xfs partition, also off btrfs.
    # Size both workers to leave CPU and memory for local development on Apollo.
    vms.k3s-worker-1 = {
      role = "agent";
      ip = "192.168.100.20";
      mac = "02:00:00:00:00:20";
      vsockCid = 20;
      vcpu = 6;
      cpuSet = cores 5 7;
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
      vcpu = 6;
      cpuSet = cores 10 12;
      mem = 20480;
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

  systemd.services = {
    # Resolve the S4510 controller on each boot since MSI numbers can move.
    s4510-irq = {
      wantedBy = [ "multi-user.target" ];
      requires = [ s4510DeviceUnit ];
      after = [ s4510DeviceUnit ];
      before = [ "microvm@k3s-server-1.service" ];
      serviceConfig.Type = "oneshot";
      script = ''
        test "$(cat /sys/devices/system/cpu/cpu15/topology/thread_siblings_list)" = 15,31
        disk=$(readlink -e ${lib.escapeShellArg s4510Device})
        controller=$(readlink -e "/sys/class/block/''${disk##*/}/device/../../../..")
        test "$(readlink -e "$controller/driver")" = /sys/bus/pci/drivers/ahci
        for irq in "$controller"/msi_irqs/*; do
          test -f "$irq"
          echo 15 > "/proc/irq/''${irq##*/}/smp_affinity_list"
          test "$(cat "/proc/irq/''${irq##*/}/effective_affinity_list")" = 15
        done
      '';
    };
    # Give control-plane VMs higher IO priority and prefer workers for OOM kills.
    "microvm@k3s-server-1".serviceConfig = {
      IOWeight = 1000;
      OOMScoreAdjust = -500;
    };
    # The etcd image lives on the S4510 LV (disko apollovg/etcd). Without the
    # mount, etcd-disk-prepare would zero-fill a fresh image into the empty
    # mountpoint on the root fs and the guard would refuse k3s; fail the
    # start instead.
    "microvm@k3s-server-1".unitConfig.RequiresMountsFor = [ "/var/lib/etcd-disks" ];
    # 2026-11-21: worker-2's new farm pool shares the S4510 with etcd.
    # io.max on the PHYSICAL by-id device accounts for DM/LVM remapped IO;
    # only this VM's S4510 traffic is capped, not its existing NVMe pool or
    # the etcd VM. No iocost/BFQ dependency (unlike io.weight).
    # Conservative mixed-IO ceiling: 350 MB/s total (100 read + 250 write),
    # 5000 IOPS per direction. This is headroom, not a latency guarantee:
    # validate server-1 WAL fsync p99 under reseed load; stop above 10ms.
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
      # Keep builds on the host side of CCD0, away from SATA completions.
      AllowedCPUs = "0-3,16-19";
    };
  };
  # CPUWeight only divides contended CPU time; it does not stop a vCPU thread
  # that wakes up from queueing behind a running build thread on the same CPU.
  # After the 2026-11-11 switch, apollo workers still saw 11-37% steal
  # with nix-daemon at 6.5 cores. SCHED_IDLE builds are preempted as soon as
  # anything else wants the CPU, so builds only use otherwise idle time.
  nix.daemonCPUSchedPolicy = "idle";
  nix.daemonIOSchedClass = "idle";

  # The daemon runs as root and cannot rely on Jake's SSH config or agent.
  programs.ssh.knownHosts."[${peer.lanIp}]:${toString peer.sshPort}".publicKey =
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDKf6CLGRmwHfLW2CjTe+aqlK+wv2rgA7Js8Q4Ok4o8R";
  nix.distributedBuilds = true;
  nix.buildMachines = [
    {
      hostName = "${peer.lanIp}:${toString peer.sshPort}";
      protocol = "ssh-ng";
      sshUser = "jake";
      sshKey = "/home/jake/.ssh/id_ed25519_artemis";
      systems = [ "x86_64-linux" ];
      maxJobs = 2;
      supportedFeatures = [
        "benchmark"
        "big-parallel"
        "kvm"
        "nixos-test"
      ];
    }
  ];
  nix.settings.builders-use-substitutes = true;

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
  # this file's overrides.conf and never took effect (io.weight stayed 50).
  # The VM system images share the NVMe with /home and swap. Both etcd
  # data images now live on the S4510.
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
    # 2026-11-11. Set live that day, persisted here.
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
