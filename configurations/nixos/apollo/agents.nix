{ lib, pkgs, ... }:
let
  codex = lib.getExe' pkgs.codex-bin "codex";

  codexDaemon = {
    Install.WantedBy = [ "default.target" ];
    Service = {
      Type = "oneshot";
      RemainAfterExit = true;
      Slice = "agents.slice";
      # Bootstrap can replace the daemon serving open terminals.
      ExecStart = "${codex} app-server daemon start";
    };
  };
in
{
  # 2026-11-12: only new agent launches enter agents.slice. Existing sessions
  # keep their current cgroup until relaunched after Apollo's system/HM switch.
  home-manager.users.jake.programs.agent-scope.enable = true;

  users.users.jake.linger = true;
  home-manager.users.jake.systemd.user.services = {
    codex-remote-control = lib.recursiveUpdate codexDaemon {
      Unit.Description = "Codex app server with Remote Control";
      Service.ExecStartPre = "${codex} app-server daemon enable-remote-control";
    };
    codex-alt-daemon = lib.recursiveUpdate codexDaemon {
      Unit.Description = "Codex alternate app server";
      Service.Environment = "CODEX_HOME=%h/.codex-alt";
    };
  };

  # Delegate=yes is reported as a boolean even when only selected controllers
  # are delegated. Apollo currently has cpu/memory/pids but no io; name io
  # explicitly so the user manager can enforce IOWeight on agents.slice.
  # systemd's upstream user@.service already sets DelegateSubgroup=init.scope.
  systemd.services."user@1000" = {
    overrideStrategy = "asDropin";
    serviceConfig.Delegate = "cpu memory pids io";
    # The orchestrator owns rollout; do not restart the user manager on switch.
    restartIfChanged = false;
  };
}
