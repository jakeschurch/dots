{ lib, pkgs, ... }:
let
  codex = lib.getExe' pkgs.codex-bin "codex";
  policyPython = pkgs.python3.withPackages (ps: [ ps.tomlkit ]);
  checkSessions = "rtk ${lib.getExe pkgs.python3} -I ${./stale-sessions.py}";

  agentMemory = builtins.fetchGit {
    url = "https://git.jakeschurch.com/jake/agent-memory.git";
    ref = "main";
    rev = "2eb824b53882c1562d9e766299e9dd5c05fecd12";
  };
  memorySync = pkgs.writeShellScriptBin "agent-memory-sync" ''
    exec ${pkgs.python3}/bin/python3 -I ${agentMemory}/agent-memory-sync.py
  '';
  memoryContext = pkgs.writeShellScriptBin "agent-memory-context" ''
    exec ${pkgs.python3}/bin/python3 -I ${agentMemory}/agent-memory-context.py "$@"
  '';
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
  home-manager.users.jake.home.file."Projects/nix-foundry/orders/stale-sessions.toml".text = ''
    [order]
    description = "Request triage of stale Foundry sessions"
    trigger = "cooldown"
    interval = "15m"
    exec = "${checkSessions}"
    timeout = "60s"
  '';
  home-manager.users.jake.home.file."Projects/nix-foundry/orders/supervisor-mail.toml".text = ''
    [order]
    description = "Wake Foundry supervisors for unread mail sent without --notify"
    trigger = "event"
    on = "mail.sent"
    exec = "${checkSessions} --mail-only"
    timeout = "60s"
  '';

  home-manager.users.jake.imports = [
    ({ lib, ... }: {
      home.activation.codexShellPolicy =
        lib.hm.dag.entryBetween [ "activateAgentPlugins" ] [ "linkGeneration" ]
          ''
            run ${policyPython}/bin/python3 -I ${./codex-shell-policy.py}
          '';

      home.activation.installMemoryHooks = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        run ${memoryContext}/bin/agent-memory-context --install
      '';
    })
  ];

  home-manager.users.jake.home.packages = [
    memorySync
    memoryContext
  ];

  home-manager.users.jake.systemd.user.timers.agent-memory-sync = {
    Unit.Description = "Refresh the shared agent memory index";
    Timer = {
      OnStartupSec = "1m";
      OnUnitActiveSec = "10m";
    };
    Install.WantedBy = [ "timers.target" ];
  };

  users.users.jake.linger = true;
  home-manager.users.jake.systemd.user.services = {
    agent-memory-sync = {
      Unit.Description = "Index local Codex and Claude memory summaries";
      Service = {
        Type = "oneshot";
        ExecStart = "${memorySync}/bin/agent-memory-sync";
      };
    };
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
