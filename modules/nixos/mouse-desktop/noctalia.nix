{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.profiles.noctalia.enable = lib.mkEnableOption "Noctalia on Umbriel" // {
    default = config.profiles.mouseDesktop.enable;
  };

  config = lib.mkIf config.profiles.noctalia.enable {
    services.displayManager.noctalia-greeter = {
      enable = true;
      extraArgs = [
        "--"
        "--session"
        "Umbriel"
      ];
    };
    xdg.portal.extraPortals = [ pkgs.luciole ];
    programs.umbriel.enable = true;
    programs.noctalia = {
      enable = true;
      recommendedServices.enable = true;
    };
    environment.etc."xdg/umbriel/config.toml".source = ./umbriel.toml;
    environment.etc."xdg/noctalia/config.toml".source = ./noctalia.toml;
    environment.systemPackages = with pkgs; [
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
    ];
  };
}
