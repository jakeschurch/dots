{
  config,
  flake,
  lib,
  pkgs,
  ...
}:
let
  palette = import ../../../modules/data/gruvbox.nix;
  toml = pkgs.formats.toml { };
  mouseDesktop = builtins.fromTOML (
    builtins.readFile ../../../modules/nixos/mouse-desktop/umbriel.toml
  );
  apollo = builtins.fromTOML (builtins.readFile ./noctalia-settings.toml);
  minimize = "fr4j4/hyprland-minimize";
  shell = apollo // {
    widget = removeAttrs apollo.widget [ "minimized" ];
    plugin_settings = removeAttrs apollo.plugin_settings [ minimize ];
  };
in
{
  options.profiles.apollo.umbriel.enable = lib.mkEnableOption "Apollo's Umbriel login session";

  config = lib.mkIf config.profiles.apollo.umbriel.enable {
    programs.umbriel = {
      enable = true;
      # Apollo's dwindle layout needs centered focus with the other tiles hidden.
      package = pkgs.umbriel.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [
          ./umbriel-focus.patch
          ./umbriel-equalize.patch
        ];
      });
    };
    services.displayManager.noctalia-greeter = {
      enable = true;
      settings = {
        user.default = "jake";
        session.default = "Umbriel";
        appearance.scheme = "Gruvbox";
      };
    };

    # Umbriel's portal policy already prefers Luciole, falling back to GTK.
    xdg.portal.extraPortals = [ pkgs.luciole ];
    systemd.user.services.umbriel-gamma = {
      description = "Warm desktop and software brightness for Umbriel";
      wantedBy = [ "umbriel-session.target" ];
      partOf = [ "umbriel-session.target" ];
      after = [ "umbriel.service" ];
      serviceConfig = {
        Type = "dbus";
        BusName = "rs.wl-gammarelay";
        ExecStart = "${pkgs.wl-gammarelay-rs}/bin/wl-gammarelay-rs run";
        ExecStartPost = "${pkgs.systemd}/bin/busctl --user set-property rs.wl-gammarelay / rs.wl.gammarelay Temperature q 4000";
        Restart = "on-failure";
      };
    };

    environment.systemPackages = [
      (pkgs.writeShellApplication {
        name = "umbriel-reconnect-hdmi";
        runtimeInputs = [
          config.programs.umbriel.package
          pkgs.coreutils
          pkgs.jq
          pkgs.util-linux
        ];
        text = builtins.readFile ./umbriel-reconnect-hdmi.sh;
      })
      (pkgs.writeShellApplication {
        name = "umbriel-display-step";
        runtimeInputs = with pkgs; [
          systemd
          util-linux
          gawk
          noctalia
        ];
        text = builtins.readFile ./umbriel-display-step.sh;
      })
    ];

    systemd.user.services.xremap.partOf = [ "graphical-session.target" ];

    # Browser "Show in folder" requests bypass the directory MIME association.
    home-manager.users.jake.xdg.dataFile."dbus-1/services/org.freedesktop.FileManager1.service".source =
      "${pkgs.luciole}/share/dbus-1/services/dev.noctalia.luciole.FileManager1.service";

    # Keep idle providers accessible through Mod+I without occupying bar space.
    home-manager.users.jake.programs.noctalia-agents.package =
      flake.inputs.noctalia-agents.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs
        {
          patches = [
            ../../../lib/noctalia-agents/codex-desktop.patch
            ../../../lib/noctalia-agents/desktop-cards.patch
          ];
          postPatch = ''
            substituteInPlace bar.luau \
              --replace-fail '  local vertical = barWidget.isVertical()' \
              $'  barWidget.setVisible(busy + waiting > 0)\n  local vertical = barWidget.isVertical()'
          '';
        };

    home-manager.users.jake.xdg.configFile = {
      # Only the shell's config root changes. Both sessions share plugin data and GUI state.
      "umbriel/noctalia/config.toml".source = toml.generate "apollo-noctalia.toml" (
        lib.recursiveUpdate shell {
          include.files = [ "~/.config/noctalia/window-colors.toml" ];
          shell.polkit_agent = true;
          dock.reserve_space = false;
          # One gamma client per output. The LG has no working DDC brightness control.
          nightlight.enabled = false;
          nightlight.force = false;
          idle.behavior = {
            lock = {
              enabled = true;
              action = "lock";
              timeout = 300;
            };
            screen-off = {
              enabled = false;
              action = "screen_off";
              timeout = 600;
            };
          };
          plugins.enabled = lib.remove minimize apollo.plugins.enabled;
          bar.default.start = lib.remove "minimized" apollo.bar.default.start;
          theme.templates = {
            enable_builtin_templates = true;
            builtin_ids = [ "luciole" ];
          };
          wallpaper.fill_color = palette.dark0_hard;
          wallpaper.directory = "${config.home-manager.users.jake.home.homeDirectory}/Pictures/Wallpapers";
        }
      );

      "umbriel/config.toml".source = toml.generate "apollo-umbriel.toml" (
        builtins.fromTOML (builtins.readFile ./umbriel.toml)
        // {
          appearance = {
            prefer_no_csd = true;
            border_width = 3;
            corner_radius = 10;
            inherit (mouseDesktop.appearance) title_bar;
          };
          colors = with palette; {
            background = dark0_soft;
            text_primary = light1;
            text_muted = light4;
            accent_primary = bright_purple;
            accent_secondary = bright_orange;
            warning = bright_yellow;
            error = bright_red;
            insert_hint = "${bright_aqua}80";
            border.focused = bright_purple;
            border.unfocused = "${bright_purple}66";
            overview.badge = bright_orange;
            overview.workspace_background = dark0;
            title_bar = {
              # Umbriel 1.1 draws even transparent titles, so match each background.
              background = dark_purple;
              text = dark_purple;
              background_unfocused = dark0_soft;
              text_unfocused = dark0_soft;
              maximize = bright_green;
              minimize = bright_yellow;
              close = bright_red;
            };
          };
        }
      );
    };
  };
}
