{
  pkgs,
  lib,
  osConfig ? { },
  ...
}:
lib.mkIf (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
  home.packages =
    with pkgs;
    [
      gnupg
      keybase
    ]
    ++ lib.optional (osConfig.profiles.desktop.enable or false) keybase-gui;

  services.gpg-agent = {
    enable = true;
    enableSshSupport = false;
  };
}
