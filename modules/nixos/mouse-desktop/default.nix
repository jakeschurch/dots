{
  config,
  lib,
  pkgs,
  ...
}:
{
  imports = [ ./preferences.nix ];

  options.profiles.mouseDesktop.enable = lib.mkEnableOption "the mouse-first Plasma and Umbriel desktop";

  config = lib.mkIf config.profiles.mouseDesktop.enable {
    services = {
      desktopManager.plasma6.enable = true;
      displayManager.noctalia-greeter.enable = true;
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
    programs.umbriel.enable = true;
    programs.noctalia = {
      enable = true;
      recommendedServices.enable = true;
    };
    environment.etc."xdg/umbriel/config.toml".source = ./umbriel.toml;
    environment.etc."xdg/noctalia/config.toml".source = ./noctalia.toml;
    programs.steam.enable = true;
    programs.firefox.enable = true;
    # Umbriel's portal list overrides Plasma's lower-priority default.
    xdg.portal.configPackages = [ pkgs.kdePackages.plasma-workspace ];
    xdg.portal.extraPortals = [ pkgs.luciole ];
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
      thunderbird
      grim
      slurp
      tesseract
      wl-clipboard
      libnotify
      (writeShellApplication {
        name = "copy-screen-text";
        text = ''
          region=$(slurp)
          result=$(grim -g "$region" - | tesseract stdin stdout -l eng)
          if [[ -n "$result" ]]; then
            printf %s "$result" | wl-copy
            notify-send "Text copied"
          else
            notify-send "No text found"
          fi
        '';
      })
      bitwarden-desktop
      spotify
      zoom-us
      guvcview
      libreoffice
      kdePackages.spectacle
      kdePackages.kdegraphics-thumbnailers
      kdePackages.gwenview
      kdePackages.okular
      kdePackages.ark
      normcap
      vlc
    ];

    # KConfig reads these as fallbacks beneath writable user settings.
    environment.etc."xdg/kwinrc".text = ''
      [Windows]
      FocusPolicy=ClickToFocus
      ElectricBorderDelay=350
      [ElectricBorders]
      TopLeft=ApplicationLauncher
      BottomLeft=ShowDesktop
      BottomRight=KRunner
      [Effect-overview]
      BorderActivate=2
    '';
  };
}
