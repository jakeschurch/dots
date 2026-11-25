{
  flake,
  pkgs,
  lib,
  ...
}:
let
  inherit (flake) inputs;

  # hyprsunset control for the noctalia bar button (+ keybinds). hyprsunset owns
  # color temperature; noctalia's own [nightlight] is off so the two don't stack.
  #   sunset toggle      — neutral ⇄ last warm temperature
  #   sunset warmer|cooler — ±250K
  #   sunset reset       — back to neutral, gamma 100
  sunset = pkgs.writeShellApplication {
    name = "sunset";
    runtimeInputs = [
      pkgs.hyprland
      pkgs.libnotify
      pkgs.coreutils
    ];
    text = ''
      state="''${XDG_RUNTIME_DIR:-/tmp}/sunset-warm-temp"
      cur() { hyprctl hyprsunset temperature | tr -dc '0-9'; }
      show() {
        notify-send -t 1200 -e -a sunset \
          -h string:x-canonical-private-synchronous:sunset \
          "Night light" "$1"
      }
      case "''${1:-toggle}" in
        toggle)
          if [ -s "$state" ]; then
            hyprctl hyprsunset temperature "$(cat "$state")" >/dev/null
            show "on · $(cat "$state")K"
            rm -f "$state"
          else
            t=$(cur)
            [ "''${t:-6500}" -ge 6500 ] && t=4000
            echo "$t" >"$state"
            hyprctl hyprsunset identity >/dev/null
            show "off"
          fi
          ;;
        warmer) rm -f "$state"; hyprctl hyprsunset temperature -250 >/dev/null; show "$(cur)K" ;;
        cooler) rm -f "$state"; hyprctl hyprsunset temperature +250 >/dev/null; show "$(cur)K" ;;
        reset)
          rm -f "$state"
          hyprctl hyprsunset identity >/dev/null
          hyprctl hyprsunset gamma 100 >/dev/null
          show "reset"
          ;;
        *) echo "usage: sunset [toggle|warmer|cooler|reset]" >&2; exit 2 ;;
      esac
    '';
  };

  # Random wallpaper from ~/.dots/wallpapers: videos → mpvpaper (NVDEC, pauses
  # when a fullscreen/maximized window hides it), images → hyprpaper (static).
  wallpaper = pkgs.writeShellApplication {
    name = "wallpaper";
    runtimeInputs = with pkgs; [
      mpvpaper
      hyprpaper
      jq
      procps
      findutils
      coreutils
      uwsm
    ];
    text = ''
      dir="''${WALLPAPER_DIR:-$HOME/.dots/wallpapers}"
      file="''${1:-$(find -L "$dir" -maxdepth 1 -type f \
        \( -iname '*.mp4' -o -iname '*.webm' -o -iname '*.mkv' -o -iname '*.mov' \
           -o -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' -o -iname '*.jxl' \) \
        | shuf -n1)}"
      [ -n "$file" ] || { echo "no wallpapers in $dir" >&2; exit 1; }

      # Match on the store path, not -x: the nix wrapper renames the process
      # to `.mpvpaper-wrapp`, so `pkill -x mpvpaper` never matched and every
      # cycle leaked another mpvpaper decoding a video in the background.
      pkill -f '/bin/(\.)?mpvpaper(-wrapped)?( |$)' || true
      pkill -f '/bin/(\.)?hyprpaper(-wrapped)?( |$)' || true

      case "''${file,,}" in
        *.mp4 | *.webm | *.mkv | *.mov)
          exec uwsm app -- mpvpaper -p -a MAX \
            -o "hwdec=nvdec loop-file=inf no-audio panscan=1.0" ALL "$file"
          ;;
        *)
          conf="''${XDG_RUNTIME_DIR:-/tmp}/hyprpaper.conf"
          {
            echo "splash = false"
            echo "ipc = false"
            hyprctl monitors -j | jq -r --arg p "$file" \
              '.[].name | "wallpaper {\n  monitor = \(.)\n  path = \($p)\n  fit_mode = cover\n}"'
          } >"$conf"
          exec uwsm app -- hyprpaper -c "$conf"
          ;;
      esac
    '';
  };

  # Nixpkgs builds these plugins against its matching Hyprland package.
  inherit (pkgs.hyprlandPlugins) hyprbars;
  # Keep upstream compatibility pins aligned with the compositor's render API.
  new-render-contexts = lib.versionAtLeast pkgs.hyprland.version "0.57";
  dynamic-cursors = pkgs.hyprlandPlugins.hypr-dynamic-cursors.overrideAttrs {
    src = pkgs.fetchFromGitHub {
      owner = "VirtCode";
      repo = "hypr-dynamic-cursors";
      rev =
        if new-render-contexts then
          "2a8d0b735328d874a78ca93b2f201649f712a74a"
        else
          "5a224284872208b5324759d535d65061043725de";
      hash =
        if new-render-contexts then
          "sha256-PSt/SRtemvsoGYNFJ7YLiXGxT8EJe3AhmGwt5Vt79aA="
        else
          "sha256-BQjuQplkQFA30/7evDxmEAvr2ArIG09JffEBQhuzo80=";
    };
  };

  # Keeps floating windows from being dragged off-screen. Built against the
  # same pkgs.hyprland as the compositor so the plugin ABI matches.
  confined-floats = pkgs.hyprlandPlugins.mkHyprlandPlugin {
    pluginName = "confined-floats";
    version = "0-unstable-2026-11-15";
    src = pkgs.fetchFromGitHub {
      owner = "mennemann";
      repo = "hyprland-confined-floats";
      rev = "861f1220a5a37c13284ce5d24a3cf6c046fe2d38";
      hash = "sha256-70qfYZtFiHwyIh3PB56oNiRy3mfmCdXvkCbPEp2J4jQ=";
    };
    nativeBuildInputs = [ pkgs.cmake ];
    meta = {
      homepage = "https://github.com/mennemann/hyprland-confined-floats";
      description = "Hyprland plugin that prevents floating windows from leaving the screen";
      license = lib.licenses.bsd3;
      platforms = lib.platforms.linux;
    };
  };
in
{
  programs.hyprland = {
    enable = true;
    xwayland.enable = true;
    withUWSM = true;

  };

  xdg.portal = {
    enable = true;
    extraPortals = [
      pkgs.xdg-desktop-portal-gtk # file picker, misc
    ];
  };

  environment = {
    systemPackages = with pkgs; [
      hyprsunset

      (pkgs.writeScriptBin "ocr-shot" (builtins.readFile ./ocr-shot.sh))

      # Refresh noctalia-shell after a rebuild WITHOUT restarting the Wayland
      # session. A new noctalia store path changes QS_CONFIG_PATH, which moves
      # quickshell's IPC socket — so the running instance must be replaced. Only
      # the shell process is touched; the compositor/session is left alone.
      #
      # NOTE: do NOT use `pkill -x quickshell` here — Noctalia's Nix wrapper
      # runs as `.noctalia-wrapped`. `noctalia list` was removed in v5, so find
      # precisely that wrapper instead. This works regardless of its store path.
      (pkgs.writeShellScriptBin "reload-noctalia" ''
        pids() {
          # Older builds ran as `.noctalia-wrapped`; current ones exec
          # `.../bin/noctalia` directly. Anchor at end-of-cmdline so
          # `noctalia msg ...` clients never match.
          ${pkgs.procps}/bin/pgrep -f '/bin/(\.noctalia-wrapped|noctalia)$' || true
        }
        for pid in $(pids); do kill "$pid" 2>/dev/null || true; done
        # wait for the IPC socket to drain so the relaunch isn't seen as a dup
        for _ in $(seq 1 20); do
          [ -z "$(pids)" ] && break
          ${pkgs.coreutils}/bin/sleep 0.1
        done
        ${pkgs.uwsm}/bin/uwsm app -- noctalia
        ${pkgs.libnotify}/bin/notify-send 'noctalia reloaded 👍'
      '')

      (pkgs.writeShellScriptBin "smart-kill" ''
        class=$(${pkgs.hyprland}/bin/hyprctl activewindow -j | ${pkgs.jq}/bin/jq -r ".class")
        if [ "$class" = "Steam" ] || [ "$class" = "Bitwarden" ]; then
          ${pkgs.xdotool}/bin/xdotool getactivewindow windowunmap
        else
          ${pkgs.hyprland}/bin/hyprctl dispatch 'hl.dsp.window.close()'
        fi
      '')

      (pkgs.writeShellScriptBin "claude-box" ''
        # New tmux session (random name) running claude /remote-control in $PWD.
        session="claude-$RANDOM"
        ${pkgs.tmux}/bin/tmux new-session -d -s "$session" -c "$PWD" \
          'claude --dangerously-skip-permissions /remote-control'
        echo "started $session"
        # attach when run from a terminal; stay detached otherwise
        [ -t 1 ] && exec ${pkgs.tmux}/bin/tmux attach -t "$session"
      '')

      (tesseract5.override {
        enableLanguages = [
          "eng"
          "osd"
        ];
      })
      slurp
      grim
      xdotool

      # noctalia community-plugin runtime deps (spawned from noctalia's PATH)
      socat # hyprland-minimize: reads Hyprland's event socket
      zbar # screen-toolkit: QR decode
      qrencode # screen-toolkit: QR encode
      imagemagick # screen-toolkit: palette / lens / annotate
      translate-shell # screen-toolkit: OCR translate

      hyprshot
      hyprpicker
      cliphist
      wl-clip-persist
      nautilus
      tuigreet
      inputs.rose-pine-hyprcursor.packages.${pkgs.stdenv.hostPlatform.system}.default
      wallpaper
      sunset
      inputs.noctalia.packages.${pkgs.stdenv.hostPlatform.system}.default
      wl-clipboard-rs
      libnotify
    ];

    etc."greetd/environments".text = ''
      hyprland
      fish
      zsh
      bash
    '';

    variables = {
      NIXOS_OZONE_WL = "1";
      # Plugin .so paths for hyprland.lua to hl.plugin.load() at config parse.
      # The Lua configuration loads them explicitly from these store paths.
      HYPR_PLUGIN_HYPRBARS = "${hyprbars}/lib/libhyprbars.so";
      HYPR_PLUGIN_DYNAMIC_CURSORS = "${dynamic-cursors}/lib/libhypr-dynamic-cursors.so";
      HYPR_PLUGIN_CONFINED_FLOATS = "${confined-floats}/lib/libconfined-floats.so";
    };
  };
}
