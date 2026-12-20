{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.profiles.mouseDesktop.preferences;
  remote = "https://git.jakeschurch.com/${cfg.user}/desktop-preferences.git";
  sync = pkgs.writeShellApplication {
    name = "desktop-preferences";
    runtimeInputs = with pkgs; [
      git
      python3
      util-linux
    ];
    text = ''
      export GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0
      cd "$HOME/.local/state/desktop-preferences" || exit 1
      test "$(git remote get-url --push --all origin)" = "${remote}"
      test "$(git branch --show-current)" = main
      exec 9>.git/preferences.lock
      flock -n 9 || exit 0
      python3 ${./.}/preferences.py export
      git add -- desktop.json
      if ! git diff --cached --quiet -- desktop.json; then
        git -c user.name=Desktop -c user.email=desktop@localhost commit -m "Update desktop preferences" -- desktop.json
      fi
      git push origin HEAD:main
    '';
  };
in
{
  options.profiles.mouseDesktop.preferences = lib.mkOption {
    default = null;
    description = "Optional Forgejo account and runtime Git credential file for private desktop preferences.";
    type = lib.types.nullOr (
      lib.types.submodule {
        options = {
          user = lib.mkOption { type = lib.types.strMatching "[a-z_][a-z0-9_-]*"; };
          credentialFile = lib.mkOption { type = lib.types.strMatching "/run/[^[:space:]]+"; };
        };
      }
    );
  };

  config =
    lib.mkIf (cfg != null && (config.profiles.noctalia.enable || config.profiles.plasma.enable))
      {
        programs.git = {
          enable = true;
          config = {
            credential."${remote}" = {
              username = cfg.user;
              useHttpPath = true;
              # Only read the SOPS file. Git also calls helpers for store and erase.
              helper = ''!f() { if [ "$1" = get ]; then git credential-store --file=${lib.escapeShellArg cfg.credentialFile} get; fi; }; f'';
            };
            http."${remote}".followRedirects = false;
          };
        };
        systemd.user.services.desktop-preferences = {
          unitConfig.ConditionUser = cfg.user;
          unitConfig.ConditionPathExists = "%h/.local/state/desktop-preferences/.git";
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${sync}/bin/desktop-preferences";
            UMask = "0077";
            TimeoutStartSec = "2min";
          };
        };
        systemd.user.timers.desktop-preferences = {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnStartupSec = "5min";
            OnUnitInactiveSec = "30min";
          };
        };
      };
}
