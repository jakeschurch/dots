{ config, lib, ... }:
let
  workspaceNames = (map toString (lib.lists.range 1 9)) ++ [ "s" ];
  WithBindingFallthrough =
    bindingAttrs:
    let
      alphaNumKeys = lib.strings.stringToCharacters "abcdefghijklmnopqrstuvwxyz1234567890";

      nonAlphaNumKeys = [
        # control
        "esc"
        "enter"
        "tab"
        "backspace"
        "space"
        "home"
        "end"

        # arrows
        "left"
        "right"
        "up"
        "down"

        # function
        "f1"
        "f2"
        "f3"
        "f4"
        "f5"
        "f6"
        "f7"
        "f8"
        "f9"
        "f10"
        "f11"
        "f12"
        "f13"
        "f14"
        "f15"
        "f16"
        "f17"
        "f18"
        "f19"
        "f20"

        # punctuation
        "minus"
        "equal"
        "backslash"
        "semicolon"
        "comma"
        "period"
        "slash"
      ];

      allKeys = alphaNumKeys ++ nonAlphaNumKeys;
      fallthroughKeys = lib.lists.subtractLists (builtins.attrNames bindingAttrs) allKeys;
    in
    bindingAttrs
    // (builtins.listToAttrs (
      map (key: {
        name = key;
        value = "mode main";
      }) fallthroughKeys
    ));
in
{
  programs.aerospace = {
    enable = true;
    launchd.enable = true;

    settings = {
      # v2 stops inferring persistent workspaces from keybindings; list them
      # explicitly to keep the v1 behavior.
      config-version = 2;
      persistent-workspaces = workspaceNames;

      enable-normalization-flatten-containers = true;
      enable-normalization-opposite-orientation-for-nested-containers = true;
      automatically-unhide-macos-hidden-apps = true;

      exec.inherit-env-vars = true;

      after-startup-command = [
        "exec-and-forget /usr/bin/open -a Bitwarden"
      ];

      start-at-login = true;

      # Mouse follows focus when focused monitor changes
      on-focused-monitor-changed = [ "move-mouse window-lazy-center" ];
      default-root-container-layout = "tiles";

      # Keep the laptop screen from cramming 4+ tiles: windows with a minimum
      # width can't shrink to fit and end up overlapping or leaving blank tiles.
      on-window-detected = [
        {
          "if".app-id = "com.bitwarden.desktop";
          run = "layout floating";
        }
        {
          "if".app-id = "com.tinyspeck.slackmacgap";
          run = "move-node-to-workspace s";
        }
      ];

      gaps = {
        inner = {
          horizontal = 16;
          vertical = 16;
        };
        outer = {
          left = 12;
          bottom = 12;
          top = 12;
          right = 12;
        };
      };

      workspace-to-monitor-force-assignment = builtins.foldl' (
        acc: name:
        {
          "${name}" =
            if name == "1" || name == "s" then
              [
                "^built-in.*"
                "main"
              ]
            else
              # Match an external display even when macOS makes it the main display.
              [
                "^(?!built-in).*$"
                "main"
              ];
        }
        // acc
      ) { } workspaceNames;

      mode =
        let
          WorkspaceSwitchingBindings = builtins.foldl' (
            acc: name:
            {
              "cmd-shift-${name}" = [
                "move-node-to-workspace ${name}"
                "workspace ${name}"
              ];
            }
            # cmd-s reserved for viewing slack
            // lib.optionalAttrs (name != "s") {
              "cmd-${name}" = "workspace ${name}";
            }
            // acc
          ) { } workspaceNames;
        in
        {
          main = {
            binding = WorkspaceSwitchingBindings // {
              # See: https://nikitabobko.github.io/AeroSpace/goodies#open-a-new-window-with-applescript

              # i3 wraps focus by default
              cmd-h = [
                "fullscreen off"
                "focus --boundaries all-monitors-outer-frame --ignore-floating left"
              ];
              cmd-j = [
                "fullscreen off"
                "focus --boundaries all-monitors-outer-frame --ignore-floating down"
              ];
              cmd-k = [
                "fullscreen off"
                "focus --boundaries all-monitors-outer-frame --ignore-floating up"
              ];
              cmd-l = [
                "fullscreen off"
                "focus --boundaries all-monitors-outer-frame --ignore-floating right"
              ];

              cmd-q = "close --quit-if-last-window";
              cmd-m = "macos-native-minimize";

              cmd-equal = "balance-sizes";
              cmd-minus = "flatten-workspace-tree";
              cmd-shift-v = "layout tiles vertical";

              cmd-shift-h = "move left --boundaries all-monitors-outer-frame";
              cmd-shift-j = "move down --boundaries all-monitors-outer-frame";
              cmd-shift-k = "move up --boundaries all-monitors-outer-frame";
              cmd-shift-l = "move right --boundaries all-monitors-outer-frame";

              # apps
              # open -a sends a reopen event, which also restores a minimized window.
              cmd-enter = "exec-and-forget open -a WezTerm";
              cmd-shift-enter = "exec-and-forget open -na Wezterm";
              cmd-shift-o = "exec-and-forget open -na \"Google Chrome\"";

              # Like Hyprland's focus toggle: focused window takes the whole workspace,
              # the tree is untouched so toggling back restores the layout. Moving
              # focus (cmd-hjkl) leaves it, so a forgotten fullscreen can't overlap.
              cmd-f = "fullscreen";

              cmd-e = "swap up --wrap-around --swap-focus";

              # Not supported, because this command is redundant in AeroSpace mental model.
              # See: https://nikitabobko.github.io/AeroSpace/guide#floating-windows
              cmd-shift-space = "layout floating tiling";

              # `focus parent`/`focus child` are not yet supported, and it's not clear whether they should be supported at all
              # cmd-a = "focus parent";

              cmd-s = [
                "workspace s"
                "exec-and-forget osascript -e 'tell application \"Slack\" to activate'"
              ];

              cmd-shift-r = "reload-config";

              cmd-r = "mode resize";
              cmd-p = "mode powermenu";

              cmd-o = "mode app";
              cmd-comma = "exec-and-forget open -a \"Notion Calendar\"";
            };
          };

          app = {
            binding =
              let
                mkActivationBinding = app: [
                  "exec-and-forget osascript -e 'tell application \"${app}\" to activate'"
                  "mode main"
                ];
              in
              builtins.mapAttrs (_name: mkActivationBinding) {
                enter = "Wezterm";
                o = "Google Chrome";
                z = "zoom.us";
                n = "Notion";
                comma = "Notion Calendar";
                m = "spotify";
              }
              // {
                esc = "mode main";
              };
          };

          resize = {
            binding = WithBindingFallthrough {
              h = "resize width -150";
              j = "resize height -150";
              k = "resize height +150";
              l = "resize width +150";
            };
          };

          powermenu = {
            binding =
              let
                mkPowerBinding = action: [
                  "exec-and-forget ${action}"
                  "mode main"
                ];
              in
              WithBindingFallthrough (
                builtins.mapAttrs (_name: mkPowerBinding) {
                  r = "sudo shutdown -r now"; # restart
                  s = "pmset sleepnow"; # sleep
                  p = "sudo shutdown -h now"; # power off
                  l = "/usr/bin/osascript -e 'tell application \"System Events\" to keystroke \"q\" using {control down, command down}'";
                }
              );
          };
        };
    };
  };

  # AeroSpace ships ad-hoc signed, so the Accessibility (TCC) grant is pinned
  # to the binary's cdhash and goes stale whenever the package changes. TCC
  # can't be managed declaratively (SIP-protected; PPPC needs MDM), so on
  # package change: drop the stale entry and open the settings pane. Runs
  # before setupLaunchAgents so the restarted agent re-prompts cleanly.
  home.activation.aerospaceAccessibility =
    lib.hm.dag.entryBetween [ "setupLaunchAgents" ] [ "writeBoundary" ]
      ''
        stateFile="${config.xdg.stateHome}/aerospace/tcc-store-path"
        current="${config.programs.aerospace.package}"
        previous="$(cat "$stateFile" 2>/dev/null || true)"

        if [ -z "$previous" ]; then
          # First run: assume any existing grant is valid; just record.
          run mkdir -p "$(dirname "$stateFile")"
          run sh -c 'echo "$1" > "$2"' _ "$current" "$stateFile"
        elif [ "$previous" != "$current" ]; then
          verboseEcho "AeroSpace package changed; resetting Accessibility grant"
          run /usr/bin/tccutil reset Accessibility bobko.aerospace || true
          run sh -c 'echo "$1" > "$2"' _ "$current" "$stateFile"
          echo "AeroSpace changed: re-enable it in Privacy & Security > Accessibility" >&2
          run /usr/bin/open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility" || true
        fi
      '';
}
