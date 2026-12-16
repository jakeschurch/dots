{ flake, ... }:
{
  users.groups.lauren.gid = 1000;
  users.groups.jake.gid = 1001;
  users.users = {
    lauren = {
      isNormalUser = true;
      uid = 1000;
      group = "lauren";
      extraGroups = [
        "networkmanager"
        "lp"
      ];
    };
    jake = {
      isNormalUser = true;
      uid = 1001;
      group = "jake";
      extraGroups = [ "wheel" ];
      openssh.authorizedKeys.keyFiles = [ ./admin.pub ];
    };
  };
  security.sudo.wheelNeedsPassword = false;
  services.openssh = {
    enable = true;
    openFirewall = false;
    ports = [ 22222 ];
    settings = {
      AllowUsers = [ "jake" ];
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };
  networking.firewall.extraCommands = ''
    iptables -A nixos-fw -s ${flake.self.deploy.nodes.apollo.hostname}/32 -p tcp --dport 22222 -j nixos-fw-accept
  '';
  nix.settings.trusted-users = [
    "root"
    "jake"
  ];
}
