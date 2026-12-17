{
  config,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    ./noctalia.nix
    ./plasma.nix
    ./preferences.nix
  ];

  options.profiles.mouseDesktop.enable = lib.mkEnableOption "the mouse-first Plasma and Umbriel desktop";

  config = lib.mkIf (config.profiles.noctalia.enable || config.profiles.plasma.enable) {
    services = {
      printing.enable = true;
      avahi = {
        enable = true;
        nssmdns4 = true;
      };
      udisks2.enable = true;
      pipewire = {
        enable = true;
        pulse.enable = true;
        alsa.enable = true;
        alsa.support32Bit = true;
      };
    };
    security.rtkit.enable = true;
    networking.networkmanager.enable = true;
    hardware.bluetooth.enable = true;
    hardware.graphics = {
      enable = true;
      enable32Bit = true;
    };
    programs.steam.enable = true;
    programs.firefox.enable = true;
    programs.thunderbird.enable = true;
    xdg.mime.defaultApplications = {
      "x-scheme-handler/http" = "google-chrome.desktop";
      "x-scheme-handler/https" = "google-chrome.desktop";
      "text/html" = "google-chrome.desktop";
      "application/pdf" = "org.kde.okular.desktop";
      "image/jpeg" = "org.kde.gwenview.desktop";
      "image/png" = "org.kde.gwenview.desktop";
      "video/mp4" = "vlc.desktop";
    };
    environment.systemPackages = with pkgs; [
      google-chrome
      bitwarden-desktop
      spotify
      zoom-us
      guvcview
      libreoffice
      kdePackages.gwenview
      kdePackages.okular
      kdePackages.ark
      vlc
    ];
  };
}
