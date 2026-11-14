{
  config,
  lib,
  pkgs,
  ...
}:
let
  profile = config.r720.networkProfile;
  bonded = profile != "10g";
  lacp = profile == "1g-lacp";

  # TODO(first boot): replace ALL interface names and reserve these addresses.
  # The LAN mirrors apollo/artemis; 192.168.102.0/24 is reserved in cluster.nix
  # for future guests. Storage gets its own non-overlapping L2 subnet.
  gigabitPorts = [
    "TODO-1G-PORT1"
    "TODO-1G-PORT2"
    "TODO-1G-PORT3"
    "TODO-1G-PORT4"
  ];
  clusterPort = "TODO-10G-PORT1";
  storagePort = "TODO-10G-PORT2";
  externalInterface = if bonded then "bond0" else clusterPort;
in
{
  imports = [ ./hardware-configuration.nix ];

  options.r720.networkProfile = lib.mkOption {
    type = lib.types.enum [
      "1g-lacp"
      "1g-active-backup"
      "10g"
    ];
    default = "1g-lacp";
    description = ''
      NIC topology: four 1GbE ports in an 802.3ad bond, the explicit
      active-backup fallback for a non-LACP switch, or two separate 10GbE
      ports (cluster/management and storage). Linux bonding does not
      automatically switch from 802.3ad to active-backup on LACP failure.
    '';
  };

  config = {
    # TODO(first boot): select after ethtool and checking the switch port group.
    r720.networkProfile = "1g-lacp";
    warnings = [
      "R720 INSTALL DRAFT: resolve disk, NIC, IP and firmware TODOs in INSTALL.md before provisioning."
    ];

    networking = {
      hostName = "r720"; # TODO(owner): confirm the final hostname.
      networkmanager.enable = false;
      useDHCP = false;
      useNetworkd = true;
      firewall.enable = true;
      # modules/nixos/ssh.nix supplies artemis's keys, port 22222, AllowUsers
      # jake and PermitRootLogin=no. Root access is only in the rescue system.
      # TODO(network): confirm these LAN DNS servers with the reservation.
      nameservers = [ "10.10.5.1" ];
    };

    systemd.network = {
      enable = true;
      # Same ownership rule as vmetal's apollo/artemis host networking: a
      # networkd restart must preserve routes/nexthops installed by FRR later.
      config.networkConfig = {
        ManageForeignRoutes = false;
        ManageForeignNextHops = false;
      };
      netdevs."10-bond0" = lib.mkIf bonded {
        netdevConfig = {
          Kind = "bond";
          Name = "bond0";
          MTUBytes = 1500; # TODO(network): jumbo MTU only after end-to-end proof.
        };
        bondConfig = {
          Mode = if lacp then "802.3ad" else "active-backup";
          MIIMonitorSec = "100ms";
        }
        // lib.optionalAttrs lacp {
          LACPTransmitRate = "fast";
          TransmitHashPolicy = "layer3+4";
        };
      };
      networks = {
        "01-external" = {
          matchConfig.Name = externalInterface;
          address = [ "10.10.5.120/24" ]; # TODO(network): reserve unused LAN IP.
          networkConfig = {
            DHCP = "no";
            IPv6AcceptRA = false;
          };
          routes = [ { Gateway = "10.10.5.1"; } ]; # TODO(network): confirm gateway.
          linkConfig.MTUBytes = 1500;
        };
        "02-bond-members" = lib.mkIf bonded {
          matchConfig.Name = gigabitPorts;
          networkConfig = {
            Bond = "bond0";
            DHCP = "no";
            LinkLocalAddressing = "no";
            IPv6AcceptRA = false;
          };
          linkConfig = {
            MTUBytes = 1500;
            RequiredForOnline = "no";
          };
        };
        "03-storage" = lib.mkIf (!bonded) {
          matchConfig.Name = storagePort;
          address = [ "192.168.103.2/24" ]; # TODO(network): storage VLAN/subnet/IP.
          networkConfig = {
            DHCP = "no";
            IPv6AcceptRA = false;
            LinkLocalAddressing = "no";
          };
          # Deliberately no default route or DNS on the replication port.
          linkConfig = {
            MTUBytes = 1500;
            RequiredForOnline = "no";
          };
        };
      };
    };

    # 2026-11-13: the shared Nix module assumes an already-enrolled SOPS host.
    # A blank R720 has no decryption identity; preserve its Nix policy while
    # disabling just the credentials and their dependent activation script.
    # TODO(margo-0u0.160): enroll SSH/age recipients before adding secrets/VMs.
    profiles.nixCredentials.enable = false;

    users.users.root.hashedPassword = "!";
    users.users.jake = {
      isNormalUser = true;
      home = "/home/jake";
      hashedPassword = "!";
      extraGroups = [ "wheel" ];
    };
    # Shared sudo permits the authorized-key owner to administer this host.
    # No borrowed password hashes, host private keys or cluster join token.
    time.timeZone = "America/New_York";
    i18n.defaultLocale = "en_US.UTF-8";
    programs.git.enable = true;
    environment.systemPackages = with pkgs; [
      dmidecode
      ethtool
      pciutils
      smartmontools
      vim
      xfsprogs
    ];
    # Keep first-install scope physical-host only.
    virtualisation.docker.enable = lib.mkForce false;
    virtualisation.libvirtd.enable = lib.mkForce false;
    documentation.nixos.enable = false;
    system.stateVersion = "26.11";
  };
}
