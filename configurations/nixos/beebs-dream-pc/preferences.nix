{ config, lib, ... }:
let
  preferencesEnrolled = false; # Enable after enrolling the installed host key in SOPS.
in
{
  sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
  sops.secrets.desktop-preferences = lib.mkIf preferencesEnrolled {
    sopsFile = ../../../secrets/desktop-preferences.yaml;
  };
  sops.templates.desktop-preferences-credentials = lib.mkIf preferencesEnrolled {
    content = "https://lauren:${config.sops.placeholder.desktop-preferences}@git.jakeschurch.com/lauren/desktop-preferences.git\n";
    owner = "lauren";
    mode = "0400";
  };
  profiles.mouseDesktop.preferences = lib.mkIf preferencesEnrolled {
    user = "lauren";
    credentialFile = config.sops.templates.desktop-preferences-credentials.path;
  };
}
