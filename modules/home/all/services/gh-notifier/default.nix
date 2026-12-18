{
  config,
  lib,
  pkgs,
  osConfig,
  ...
}:
let
  inherit (pkgs.stdenv.hostPlatform) isDarwin isLinux;
  runner = pkgs.writeShellApplication {
    name = "gh-notifier";
    runtimeInputs = [
      pkgs.gh
    ]
    ++ lib.optionals isDarwin [ pkgs.terminal-notifier ]
    ++ lib.optionals isLinux [
      pkgs.libnotify
      pkgs.xdg-utils
      pkgs.systemd
    ];
    text = ''
      ${lib.optionalString isDarwin ''
        # launchd never rotates StandardErrorPath: keep the log plus one old copy, ~1 MB each.
        log="$HOME/Library/Logs/gh-notifier.log"
        if [ -f "$log" ] && [ "$(wc -c <"$log")" -gt 1048576 ]; then
          mv -f "$log" "$log.1"
        fi
      ''}
      exec ${pkgs.python3}/bin/python3 ${./notifier.py} "$@"
    '';
  };
in
lib.mkIf osConfig.profiles.desktop.enable {
  home.packages = [ runner ];

  systemd.user.services.gh-notifier = lib.mkIf isLinux {
    Unit = {
      Description = "Desktop notifications for authored GitHub PRs";
      After = [ "graphical-session.target" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = lib.getExe runner;
      TimeoutStartSec = 300;
    };
  };
  systemd.user.timers.gh-notifier = lib.mkIf isLinux {
    Unit.Description = "Poll GitHub PR activity every minute";
    Timer = {
      OnStartupSec = "1m";
      OnUnitActiveSec = "1m";
    };
    Install.WantedBy = [ "timers.target" ];
  };

  launchd.agents.gh-notifier = lib.mkIf isDarwin {
    enable = true;
    config = {
      ProgramArguments = [ (lib.getExe runner) ];
      RunAtLoad = true;
      StartInterval = 60;
      ProcessType = "Background";
      StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/gh-notifier.log";
    };
  };
}
