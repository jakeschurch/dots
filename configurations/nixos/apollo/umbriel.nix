{
  config,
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
  # Browser "Show in folder" requests bypass the directory MIME association.
  fileManager = pkgs.writeShellScript "apollo-file-manager" ''
    case "$XDG_CURRENT_DESKTOP" in
      umbriel|Umbriel) exec ${pkgs.luciole}/bin/luciole --file-manager-service ;;
      *) exec ${pkgs.nautilus}/bin/nautilus --gapplication-service ;;
    esac
  '';
in
{
  options.profiles.apollo.umbriel.enable = lib.mkEnableOption "Apollo's Umbriel login session";

  config = lib.mkIf config.profiles.apollo.umbriel.enable {
    programs.umbriel = {
      enable = true;
      # Apollo's dwindle layout needs centered focus with the other tiles hidden.
      package = pkgs.umbriel.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [ ./umbriel-focus.patch ];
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
    environment.systemPackages = [ pkgs.luciole ];
    systemd.user.services.xremap.partOf = [ "graphical-session.target" ];

    home-manager.users.jake.xdg.dataFile."dbus-1/services/org.freedesktop.FileManager1.service".text =
      ''
        [D-BUS Service]
        Name=org.freedesktop.FileManager1
        Exec=${fileManager}
      '';

    home-manager.users.jake.xdg.configFile = {
      "umbriel-mimeapps.list".text = ''
        [Default Applications]
        inode/directory=dev.noctalia.luciole.desktop;
      '';

      # Only the shell's config root changes. Both sessions share plugin data and GUI state.
      "umbriel/noctalia/config.toml".source = toml.generate "apollo-noctalia.toml" (
        lib.recursiveUpdate shell {
          include.files = [ "~/.config/noctalia/window-colors.toml" ];
          shell.polkit_agent = true;
          plugins.enabled = lib.remove minimize apollo.plugins.enabled;
          bar.default.center = map (
            item: if item == "minimized" then "taskbar" else item
          ) apollo.bar.default.center;
          widget.taskbar = {
            type = "taskbar";
            taskbar_max_width = 240;
          };
          theme.templates = {
            enable_builtin_templates = true;
            builtin_ids = [ "luciole" ];
          };
          wallpaper.fill_color = palette.dark0_hard;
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
