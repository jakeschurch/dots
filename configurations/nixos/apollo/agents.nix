_: {
  # 2026-11-12: only new agent launches enter agents.slice. Existing sessions
  # keep their current cgroup until relaunched after Apollo's system/HM switch.
  home-manager.users.jake.programs.agent-scope.enable = true;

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
