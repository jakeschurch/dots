{
  config,
  lib,
  pkgs,
  osConfig,
  ...
}:
let
  inherit (pkgs.stdenv.hostPlatform) isLinux isDarwin;
  home = config.home.homeDirectory;

  # One `claude remote-control` server per project, so claude.ai and the mobile
  # app can start sessions straight into the right repo. Replaces the old
  # Hyprland `claude-workspaces` autostart (three wezterm tabs).
  projects = {
    foundrybox = "${home}/Projects/foundrybox";
    vmetal = "${home}/Projects/homelab/vmetal";
    dots = "${home}/.dots";
  };

  # Run through a login zsh: service managers start with a bare environment,
  # and spawned sessions need the user's PATH (nix, git, kubectl, ...). A
  # project dir absent on this machine exits 0, which neither manager restarts.
  runner =
    name: dir:
    pkgs.writeShellScript "claude-rc-${name}" ''
      [ -d ${lib.escapeShellArg dir} ] || { echo "skip: ${dir} missing"; exit 0; }
      cd ${lib.escapeShellArg dir}
      exec ${pkgs.zsh}/bin/zsh -lc 'exec claude remote-control --name ${name} --permission-mode bypassPermissions'
    '';
in
lib.mkIf osConfig.profiles.desktop.enable {
  systemd.user.services = lib.mkIf isLinux (
    lib.mapAttrs' (
      name: dir:
      lib.nameValuePair "claude-rc-${name}" {
        Unit = {
          Description = "Claude Code remote control (${name})";
          After = [ "network-online.target" ];
        };
        Service = {
          ExecStart = runner name dir;
          Restart = "on-failure";
          RestartSec = 10;
          # The TUI redraws its "scan QR code / continue on claude.ai" banner
          # constantly (~3k journal lines/day per server). Errors stay on stderr.
          StandardOutput = "null";
        };
        Install.WantedBy = [ "default.target" ];
      }
    ) projects
  );

  launchd.agents = lib.mkIf isDarwin (
    lib.mapAttrs' (
      name: dir:
      lib.nameValuePair "claude-rc-${name}" {
        enable = true;
        config = {
          ProgramArguments = [ "${runner name dir}" ];
          RunAtLoad = true;
          # Restart on crash, not on the clean "dir missing" exit.
          KeepAlive.SuccessfulExit = false;
          ThrottleInterval = 10;
          StandardOutPath = "${home}/Library/Logs/claude-rc-${name}.log";
          StandardErrorPath = "${home}/Library/Logs/claude-rc-${name}.log";
        };
      }
    ) projects
  );
}
