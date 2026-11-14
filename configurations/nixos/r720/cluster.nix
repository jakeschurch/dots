_: {
  # 2026-11-13: margo-0u0.160 DESIGN TRACK TODO, gated separately:
  # - verify SSD PLP/fsync latency, CPU, RAM, NIC and routed network placement;
  # - enroll SOPS/age; add microvm-host + k3s-cluster and size guests;
  # - replace ONE apollo etcd voter, with quorum checks at every step;
  # - extend shared clusterNodeCidrs/FRR peers on apollo/artemis/upstream;
  # - plan Garage zones/layout + cold-data migration across physical hosts.
  # No VMs, join token, BGP sessions, forwarding, NAT or peer changes here.
  services.k3s.enable = false;

  # Reserve the next per-host guest subnet using vmetal's networkd naming.
  # TODO(network): confirm 192.168.102.0/24 is unused before provisioning.
  systemd.network.netdevs."10-microvm-br".netdevConfig = {
    Kind = "bridge";
    Name = "microvm-br";
    MTUBytes = 1500;
  };
  systemd.network.networks."10-microvm-br" = {
    matchConfig.Name = "microvm-br";
    address = [ "192.168.102.1/24" ];
    networkConfig = {
      ConfigureWithoutCarrier = true;
      DHCPServer = false;
      LinkLocalAddressing = "no";
      IPv6AcceptRA = false;
    };
    linkConfig.RequiredForOnline = "no";
  };

  # Future services.frr.config uses vmetal's integrated-config convention:
  #   frr defaults traditional
  #   router bgp 64521
  #     bgp router-id 192.168.102.1
  #     address-family ipv4 unicast
  #       network 192.168.102.0/24
  #     exit-address-family
  # Keep config EMPTY as well as bgpd disabled: NixOS starts zebra/staticd
  # whenever config is nonempty, even with bgpd=false. The later design must
  # assign an ASN, explicit peers and import/export policies before enabling.
  services.frr.bgpd.enable = false;
  # TODO(network/design): 64521 is an unallocated ASN placeholder, not approval
  # to peer. Do not copy the live hosts' unrestricted redistribution/listeners.
}
