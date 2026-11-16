{
  lib,
  config,
  pkgs,
  ...
}:
{
  home = {
    enableNixpkgsReleaseCheck = false;
    stateVersion = "25.11";

    activation = {
      diff = lib.hm.dag.entryAnywhere "";
      darwinFileLimits = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin (
        lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          #launchctl limit maxfiles 5000000 5000000
          #ulimit -n 10240
        ''
      );
    };
  };

  programs.home-manager.enable = true;

  xdg = {
    # Let Home Manager install and manage itself.
    enable = true;
    dataHome = "${config.home.homeDirectory}/.local/share";
    configHome = "${config.home.homeDirectory}/.config";
    cacheHome = "${config.home.homeDirectory}/.cache";
  };

  manual.manpages.enable = true;

  home.packages = with pkgs; [
    noto-fonts-color-emoji
    jetbrains-mono
  ];
}
