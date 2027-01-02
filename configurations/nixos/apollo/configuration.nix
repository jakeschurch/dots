{
  pkgs,
  lib,
  config,
  ...
}:
{
  imports = [
    ./hardware-configuration.nix
  ];

  # The NixOS system GC already reclaims old paths. Avoid a second,
  # user-level GC racing an unclean shutdown during large store cleanups.
  home-manager.users.jake.nix.gc.automatic = lib.mkForce false;
  home-manager.users.jake.home.packages = with pkgs; [
    lean4
    lean-fmt
  ];

  tablet.enable = true;
  profiles.desktop.enable = true;

  sops.age.sshKeyPaths = [ "/home/jake/.ssh/id_apollo" ];

  # Shared login hash for root + jake, decrypted at activation.
  # neededForUsers makes it available before user creation.
  sops.secrets."user-password" = {
    sopsFile = ../../../secrets/system.yaml;
    neededForUsers = true;
  };

  # Forgejo PAT (user jake, scope write:repository) for git over HTTPS; read by
  # the credential helper in modules/home/all/programs/git/default.nix.
  sops.secrets."forgejo-git-token" = {
    sopsFile = ../../../secrets/netrc.yaml;
    owner = "jake";
    mode = "0400";
  };

  networking = {
    hostName = "apollo";
    # NetworkManager owns wlp6s0 (wifi) so the noctalia WiFi widget can scan/connect
    # over NM's D-Bus API. enp5s0 stays on the static systemd-networkd config below —
    # mark it unmanaged so NM doesn't fight networkd over the ethernet link.
    networkmanager.enable = true;
    networkmanager.unmanaged = [ "interface-name:enp5s0" ];
    firewall.enable = false;
  };

  # WARP falls back to resolv.conf when its parser rejects NixOS's systemd
  # version. NSS must follow that file instead of bypassing it through resolve.
  # When WARP is off, resolv.conf still points to systemd-resolved's stub.
  system.nssDatabases.hosts = lib.mkForce [
    "mymachines"
    "mdns4_minimal [NOTFOUND=return]"
    "files"
    "myhostname"
    "dns"
  ];

  # vmetal generates 01-external.network with DHCP — override with static IP
  systemd.network.networks = {
    "01-external" = lib.mkForce {
      matchConfig.Name = "enp5s0";
      networkConfig = {
        DHCP = "no";
        IPv6PrivacyExtensions = "kernel";
        Address = "10.10.5.7/24";
      };
      # Metric 100 beats the NM wifi DHCP default route (600): with the cable
      # in, traffic prefers ethernet; wifi stays as automatic fallback. Both
      # links carry 10.10.5.7 (wifi via UDM DHCP reservation), and arp_filter
      # below keeps inbound ARP on whichever link the routing table prefers.
      routes = [
        {
          Gateway = "10.10.5.1";
          Metric = 100;
        }
      ];
      # Only host-originated traffic belongs in the desktop WARP tunnel.
      # Forwarded VM/container packets retain the main table and existing NAT.
      routingPolicyRules = [
        {
          Family = "both";
          IncomingInterface = "lo";
          InvertRule = true;
          Table = "main";
          Priority = 1000;
        }
      ];
      # Jumbo frames — CSS326 passes 9204 natively; UDM Pro jumbo toggle = 9000.
      # Enables 9000 MTU end-to-end for cross-host pod + Mayastor NVMf traffic.
      # microvm-br + TAP + VM eth0 already set to 9000 in vmetal. (2026-06-24)
      linkConfig.MTUBytes = 9000;
    };
    # wlp6s0 is managed by NetworkManager (see networking.networkmanager above),
    # not systemd-networkd — no "25-wireless" block here, else the two race.
  };

  # networkd-wait-online has no clean success condition on an NM+networkd hybrid
  # (NM owns the routable wifi link, networkd only holds the static enp5s0), so it
  # timed out for 120s every boot and failed. NetworkManager-wait-online.service
  # already provides network-online.target, so disable the networkd one.
  systemd.network.wait-online.enable = false;

  # Set your time zone.
  time.timeZone = "America/New_York";

  # Select internationalisation properties.
  i18n.defaultLocale = "en_US.UTF-8";
  console = {
    font = null;
    useXkbConfig = true; # use xkb.options in tty.
  };

  programs.xwayland.enable = true;

  services = {
    # Install the WARP desktop app, CLI, and daemon; enroll in Zero Trust separately.
    cloudflare-warp.enable = true;

    # Cap the journal: a runaway user service (voxtype's wedged ALSA stream,
    # ~50k lines/min) once grew it to 3.8G before anyone noticed.
    journald.settings.Journal.SystemMaxUse = "1G";

    xserver = {
      # Configure keymap in X11
      xkb.layout = "us";
    };

    # Enable CUPS to print documents.
    printing.enable = true;

    # Enable sound.
    pipewire = {
      enable = true;
      pulse.enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      wireplumber.enable = true;
      # No default-sink priority rules: they re-asserted HDMI on every boot/replug
      # and overrode manual sink selection from the noctalia audio panel. Without
      # them, wireplumber persists whichever sink you pick as the default.
    };
  };

  users.users.root = {
    hashedPasswordFile = config.sops.secrets."user-password".path;
    home = "/root";
  };

  # Define a user account. Don't forget to set a password with 'passwd'.
  hardware.i2c.enable = true; # DDC/CI for monitor brightness (noctalia)
  # Logitech udev rules (hidraw access) for the Bolt receiver — the noctalia
  # mx-control plugin talks HID++ through Solaar's libraries.
  hardware.logitech.wireless.enable = true;

  # BlueZ backs noctalia's bluetooth bar widget / control-center panel.
  # Experimental exposes device battery levels over D-Bus (shown by noctalia).
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
    settings.General.Experimental = true;
  };
  # UPower: device batteries (BT headsets, mice) in noctalia's battery widget.
  services.upower.enable = true;

  users.users.jake = {
    isNormalUser = true;
    extraGroups = [
      "lp"
      "lpadmin"
      "wheel"
      "video"
      "kvm"
      "docker"
      "i2c"
    ];
    hashedPasswordFile = config.sops.secrets."user-password".path;
    home = "/home/jake";
    packages = with pkgs; [
      tree
    ];
  };

  programs = {
    # google-chrome is installed via modules/nixos/default.nix; defaults live in
    # home-manager (modules/home/all/programs/browser.nix).
    zsh.enable = true;
    git.enable = true;
    # cap_sys_admin wrapper; screen-toolkit's recording backend (NVIDIA-friendly)
    gpu-screen-recorder.enable = true;
    bash.enable = true;
    gnupg.agent = {
      enable = true;
      enableSSHSupport = true;
    };
  };

  virtualisation.libvirtd.enable = true;

  environment.systemPackages = with pkgs; [
    vim
    wget
    pavucontrol
    pamixer
    xauth
    ddcutil
    jagex-launcher
    gdb # so `coredumpctl gdb <exe>` can walk crash cores (e.g. fish reader panics)
  ];

  security.rtkit.enable = true;

  documentation.nixos.enable = false;

  # Reduce enp5s0 to 1 combined queue (from 2) to eliminate TX multi-queue
  # interleaving. With 2 queues under the mq qdisc, different softirq CPUs
  # route forwarded VM packets to different TX sub-queues, causing out-of-order
  # delivery for the same TCP flow on the artemis side (observed: 34.8M fast
  # retransmits / 26h, 85K rcv_ooopack on a single harbor→worker connection).
  # Also bump RX ring 256→4096 to stop rx_missed_errors under burst load.
  # (2026-06-23)
  # warp-svc logs at debug by default (~80k lines/day of route/neighbour
  # chatter). RUST_LOG trims some of it, but most DEBUG output is hard-wired,
  # so journald drops it before storing. The level is wrapped in ANSI colour
  # codes (ESC[34mDEBUG), hence a bare match rather than a word boundary.
  systemd.services.cloudflare-warp = {
    environment.RUST_LOG = "warn";
    serviceConfig.LogFilterPatterns = [
      "~DEBUG"
      "~^NewNeighbour; Destination:"
    ];
  };

  systemd.services.enp5s0-nic-tuning = {
    description = "NIC queue and ring-buffer tuning for enp5s0";
    after = [ "network.target" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      ${pkgs.ethtool}/bin/ethtool -L enp5s0 combined 1 || true
      ${pkgs.ethtool}/bin/ethtool -G enp5s0 rx 4096    || true
    '';
  };

  # MTU blackhole detection — switches to MTU-capped segments when a path
  # silently drops oversized packets. Safe on cluster networks. (2026-06-23)
  boot.kernel.sysctl."net.ipv4.tcp_mtu_probing" = 2;

  # Same IP (10.10.5.7) lives on enp5s0 and wlp6s0. Without arp_filter both
  # interfaces answer ARP for it (ARP flux) and inbound can land on wifi even
  # when ethernet is up. arp_filter=1 makes the kernel answer only on the
  # interface it would route the reply out of, so ARP follows route metrics:
  # ethernet when the cable is in, wifi otherwise. (2026-09-01)
  boot.kernel.sysctl."net.ipv4.conf.all.arp_filter" = 1;

  # Prefer reclaiming page cache over swapping out anonymous memory (the
  # microvm guests' RAM). At the default 60, apollo carried 60-70 GiB of
  # swap while the hourly restic backup filled the page cache, and the
  # worker VMs logged NVMe-oF admin timeouts and path loss (18:57 and 19:21
  # on 2026-11-10); the 18:57 stall cost an etcd leader. (2026-11-10)
  # 10 -> 1 (2026-11-11, set live first): ~39 GB was still swapped, the
  # desktop's own anon (user.slice 17.6 GiB in swap) included. The VMs can
  # no longer swap at all (system-microvm.slice MemorySwapMax=0, cluster.nix),
  # so the only anon left to swap is the desktop's: reclaim cache instead.
  boot.kernel.sysctl."vm.swappiness" = 1;

  # This value defines the first NixOS version you installed on this machine.
  # Do NOT change this value unless you have manually inspected all changes it would make.
  system.stateVersion = "25.05"; # Did you read the comment?
}
