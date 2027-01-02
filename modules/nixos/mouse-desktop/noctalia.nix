{
  config,
  flake,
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
      settings = {
        appearance = {
          scheme = "Synced";
          hide_logo = true;
          scheme_selector_position = "hidden";
          corner_radius_scale = 1.25;
          wallpaper = {
            blur = 0.07;
            tint = 0.2;
          };
        };
        clock = {
          enabled = true;
          position = "top-center";
          time_format = "{:%-I:%M %p}";
          date_format = "%A, %b %-d";
        };
      };
      extraArgs = [
        "--"
        "--session"
        "Umbriel"
      ];
    };
    xdg.portal.extraPortals = [ pkgs.luciole ];
    # Noctalia Calendar uses Secret Service for account credentials.
    services.gnome.gnome-keyring.enable = true;
    security.pam.services.greetd.enableGnomeKeyring = true;
    hardware.logitech.wireless.enable = true;
    programs.umbriel.enable = true;
    # Keep the same desktop fonts when the optional Plasma session is off.
    fonts = lib.mkIf (!config.profiles.plasma.enable) {
      packages = [
        pkgs.noto-fonts
        pkgs.hack-font
      ];
      fontconfig.defaultFonts = {
        sansSerif = [ "Noto Sans" ];
        serif = [ "Noto Serif" ];
        monospace = [
          "Hack"
          "Noto Sans Mono"
        ];
      };
    };
    # Switching /etc/static can bypass both config watchers.
    system.userActivationScripts.reloadMouseDesktop = ''
      if [ -S "''${UMBRIEL_SOCKET:-}" ]; then
        ${pkgs.coreutils}/bin/timeout 5 ${config.programs.umbriel.package}/bin/umbriel msg config-reload ||
          echo "Could not reload Umbriel in the current session" >&2
        ${pkgs.coreutils}/bin/timeout 5 ${config.programs.noctalia.package}/bin/noctalia msg config-reload ||
          echo "Could not reload Noctalia in the current session" >&2
      fi
    '';
    hardware.i2c.enable = true;
    programs.firefox.preferences."browser.tabs.inTitlebar" = 0;
    programs.thunderbird.preferences."mail.tabs.drawInTitlebar" = false;
    # Keep GTK toolbar actions while Umbriel supplies the window buttons.
    programs.dconf.profiles.user.databases = [
      {
        settings."org/gnome/desktop/wm/preferences".button-layout = ":";
        locks = [ "/org/gnome/desktop/wm/preferences/button-layout" ];
      }
    ];
    programs.noctalia = {
      enable = true;
      recommendedServices.enable = true;
    };
    environment.etc."xdg/umbriel/config.toml".text =
      let
        palette = import ../../data/gruvbox.nix;
      in
      builtins.readFile ./umbriel.toml
      + ''

        [colors.title_bar]
        maximize = "${palette.bright_green}"
        minimize = "${palette.bright_yellow}"
        close = "${palette.bright_red}"
      '';
    # Umbriel Displays writes outputs.toml but doesn't create its parent.
    systemd.user.tmpfiles.rules = [
      "d %h/.config/umbriel :0700 - - -"
      # Cursor edits a writable user config. Seed only missing files and inherit system defaults.
      ''f %h/.config/umbriel/config.toml 0600 - - - include.files = ["/etc/xdg/umbriel/config.toml"]''
    ];
    environment.etc."xdg/noctalia/config.toml".source = ./noctalia.toml;
    environment.etc."noctalia-plugins".source = pkgs.linkFarm "noctalia-plugins" {
      meeting-bar = "${import ./meeting-bar.nix { inherit pkgs; }}/meeting-bar";
      # Umbriel and Konsole need the Codex panel without Hyprland or WezTerm actions.
      agents =
        flake.inputs.noctalia-agents.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs
          {
            patches = [
              ../../../lib/noctalia-agents/codex-desktop.patch
              ./codex-agents.patch
            ];
            postPatch = "${config.programs.noctalia.package}/bin/noctalia plugins lint .";
          };
    };
    environment.etc."xdg/noctalia/templates/umbriel-border.toml".text = ''
      [colors.border]
      focused = "#{{colors.primary.default.hex_stripped}}FF"
      unfocused = "#{{colors.surface_variant.default.hex_stripped}}FF"

      [colors.overview]
      badge = "#{{colors.tertiary.default.hex_stripped}}FF"
      workspace_background = "#{{colors.surface.default.hex_stripped}}FF"

      [colors.title_bar]
      background = "#{{colors.primary_container.default.hex_stripped}}FF"
      background_unfocused = "#{{colors.surface.default.hex_stripped}}FF"
      # Umbriel 1.1 renders title glyphs even with zero alpha. Match each background.
      text = "#{{colors.primary_container.default.hex_stripped}}FF"
      text_unfocused = "#{{colors.surface.default.hex_stripped}}FF"
    '';
    environment.systemPackages =
      with pkgs;
      [
        ddcutil
        # Use Budgie's transparent Wayland icon layer without starting a Budgie session.
        (budgie-desktop-view.overrideAttrs (old: {
          patches = (old.patches or [ ]) ++ [ ./desktop-menu.patch ];
          postPatch = (old.postPatch or "") + ''
            sed -i '/name="show"/,+1s/<default>false/<default>true/' data/*.gschema.xml
            substituteInPlace data/*.gschema.xml --replace-fail gnome-terminal konsole
          '';
        }))
        kdePackages.konsole
        xdg-user-dirs
        adwaita-icon-theme
        (import ../../../lib/pythonWithSolaar.nix pkgs (ps: [
          (win2xcur.override { python3Packages = ps; })
        ]))
        zenity
        git
        # Screen Toolkit uses Noctalia's own capture and annotation APIs.
        slurp
        (tesseract5.override {
          enableLanguages = [
            "eng"
            "osd"
          ];
        })
        imagemagick
        zbar
        qrencode
        translate-shell
      ]
      ++ import ./launcher.nix {
        inherit pkgs;
        noctalia = config.programs.noctalia.package;
      };
  };
}
