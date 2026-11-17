{ pkgs, lib, ... }:

{
  # Google Chrome is the browser everywhere. Installed system-side: NixOS via
  # modules/nixos/default.nix, macOS via homebrew cask (modules/darwin/homebrew.nix).
  home.sessionVariables.BROWSER =
    if pkgs.stdenv.hostPlatform.isLinux then "google-chrome-stable" else "open -a 'Google Chrome'";

  # Linux-only: darwin has no xdg mime database (macOS uses LaunchServices).
  xdg.mimeApps = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    enable = true;
    defaultApplications =
      let
        chrome = "google-chrome.desktop";
      in
      {
        "text/html" = chrome;
        "x-scheme-handler/http" = chrome;
        "x-scheme-handler/https" = chrome;
        "application/xhtml+xml" = chrome;
        # Open directories in PCManFM, not zathura's comic-book handler.
        "inode/directory" = "pcmanfm.desktop";
      };
  };
}
