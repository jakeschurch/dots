{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.profiles.plasma.enable = lib.mkEnableOption "the Plasma desktop" // {
    default = config.profiles.mouseDesktop.enable;
  };

  config = lib.mkIf config.profiles.plasma.enable {
    services.desktopManager.plasma6.enable = true;
    services.displayManager.sddm.enable = lib.mkIf (!config.profiles.noctalia.enable) true;
    # Umbriel's portal list overrides Plasma's lower-priority default.
    xdg.portal.configPackages = [ pkgs.kdePackages.plasma-workspace ];
    environment.systemPackages = with pkgs; [
      kdePackages.spectacle
      kdePackages.kdegraphics-thumbnailers
      normcap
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
