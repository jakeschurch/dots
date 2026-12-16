{
  config,
  lib,
  pkgs,
  ...
}:
let
  sync = pkgs.writeShellApplication {
    name = "desktop-preferences";
    runtimeInputs = with pkgs; [
      git
      python3
      util-linux
    ];
    text = ''
      export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0
      cd "$HOME/.local/state/desktop-preferences" || exit 1
      test "$(git remote get-url --push --all origin)" = https://git.jakeschurch.com/jake/desktop-preferences.git
      test "$(git branch --show-current)" = main
      exec 9>.git/preferences.lock
      flock -n 9 || exit 0
      python3 ${./preferences.py} export
      git add -- desktop.json
      if ! git diff --cached --quiet -- desktop.json; then
        git -c user.name=Desktop -c user.email=desktop@localhost commit -m "Update desktop preferences" -- desktop.json
      fi
      git -c credential.helper= -c credential.useHttpPath=true \
        -c "credential.helper=store --file=$CREDENTIALS_DIRECTORY/forgejo" \
        -c http.followRedirects=false push origin HEAD:main
    '';
  };
in
lib.mkIf (config.profiles.noctalia.enable || config.profiles.plasma.enable) {
  systemd.user.services.desktop-preferences = {
    unitConfig.ConditionPathExists = "%h/.local/state/desktop-preferences/.git";
    serviceConfig = {
      Type = "oneshot";
      LoadCredential = "forgejo:%h/.config/desktop-preferences/forgejo";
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
}
