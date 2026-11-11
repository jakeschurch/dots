{ flake, pkgs, ... }:
let
  clusterData = import ../../../modules/data/cluster.nix;
  k3sPkgs = flake.inputs.nixpkgs-k3s.legacyPackages.${pkgs.stdenv.hostPlatform.system};
  self = clusterData.hosts.apollo;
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
      mem = 12288; # 8→12Gi (2026-07-10): 8Gi starved the etcd voters (~122% of allocatable, 33k+ Event bloat) → apiserver lease writes timed out → ~2-min leader-election storms + registry 520s. Matches servers 4/5.
      # Dedicated zero-filled etcd image (vmetal docs/etcd-dedicated-disk.md).
      # Migration gate: on only after this server's db/ was copied to it
      # (2026-11-10). Leave on; turning it off is the rollback, and for this
      # cluster-init server only the copy-back rollback is valid.
      etcdDisk.enable = true;
    };

    vms.k3s-server-2 = {
      extraModules = [ microvmCompat ];
      role = "server";
      ip = "192.168.100.11";
      mac = "02:00:00:00:00:11";
      vsockCid = 11;
      readinessVsockPort = 9011;
      vcpu = 3; # 4→3 (2026-06-28): 1 core freed for host; etcd floor is 2, 3 has headroom
      mem = 12288; # 8→12Gi (2026-07-10): 8Gi starved the etcd voters (~122% of allocatable, 33k+ Event bloat) → apiserver lease writes timed out → ~2-min leader-election storms + registry 520s. Matches servers 4/5.
      # Dedicated zero-filled etcd image (vmetal docs/etcd-dedicated-disk.md).
      # Migration gate: on only after this server's db/ was copied to it
      # (2026-11-10). Leave on; turning it off is the rollback.
      etcdDisk.enable = true;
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
      mem = 28000;
      disk = 100;
      extraLabels = [
        "workload=storage"
        "openebs.io/engine=mayastor"
      ];
      mayastorBlockDevice = "/dev/apollovg/mayastor-w1";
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
      mem = 28000;
      disk = 100;
      dataDisk = 250;
      extraLabels = [
        "workload=storage"
        "openebs.io/engine=mayastor"
      ];
      mayastorBlockDevice = "/dev/nvmevg/mayastor-w2";
      podStoreGiB = 64; # nix-csi pod store (foundrybox-b20x.4)
      nixStoreOverlayGiB = 32; # CSI churn moves to pod store; delete old img on recreate
      extraModules = [
        microvmCompat
        { boot.kernelParams = [ "hugepages=1024" ]; }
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
    # sequentially so the 5-member quorum never loses two at once.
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

  # CPU affinity pinning (foundrybox-oh4q.4). Confine each guest's
  # cloud-hypervisor process to a DISJOINT set of WHOLE physical cores so the
  # host scheduler stops migrating vCPU threads across guests and no two guests
  # share an SMT pair. apollo has 16 physical cores; the SMT sibling of core N
  # is thread N+16.
  systemd.services = {
    "microvm@k3s-worker-1".serviceConfig.CPUAffinity = "0-3 16-19";
    "microvm@k3s-worker-2".serviceConfig.CPUAffinity = "4-7 20-23";
    "microvm@k3s-server-1".serviceConfig = {
      CPUAffinity = "8-9 24-25";
      IOWeight = 1000;
    };
    "microvm@k3s-server-2".serviceConfig = {
      CPUAffinity = "10-11 26-27";
      IOWeight = 1000;
    };
  };

  # CPU and IO priority of the VMs over user sessions (2026-11-01). Local
  # builds, test runs and games run in user.slice (or nix-daemon.service in
  # system.slice) and starved the VMs: worker-1 showed 0.29 CPU steal per vCPU
  # and an apollo stall took JetStream quorum down at 15:58 UTC.
  # cpu.weight and io.weight (iocost is on for nvme0n1, see storage.nix) only
  # divide contended capacity between siblings, so one weight on the VM units is
  # not enough:
  #  - root: system.slice and user.slice both default to 100, so a weight inside
  #    system.slice alone leaves the VMs at half of a contended machine at best.
  #    user.slice yields (drop-in: the unit file is systemd's own).
  #  - system.slice: system-microvm.slice outweighs nix-daemon and the rest, and
  #    so does virtiofsd's slice. "-" is escaped in slice names, so
  #    system-microvm\x2dvirtiofsd.slice is a sibling, not a child, of
  #    system-microvm.slice. It carries the guests' /nix/store and so is in
  #    their IO path.
  #  - inside system-microvm.slice, the per-VM IOWeight/CPUAffinity above are
  #    unchanged: etcd servers keep their 10:1 IO edge over the workers.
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
