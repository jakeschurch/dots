{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (pkgs.stdenv.hostPlatform) isDarwin isLinux;
  mail = pkgs.mcp-agent-mail;
  configDir = "${config.xdg.configHome}/mcp-agent-mail";
  endpoint = [
    "--host"
    "127.0.0.1"
    "--port"
    "8765"
    "--path"
    "/mcp/"
  ];
  server = [
    (lib.getExe mail)
    "serve"
    "--no-tui"
  ]
  ++ endpoint;
in
{
  home.packages = [ mail ];

  # One server owns the mailbox. Generate its token and both client entries before starting it.
  home.activation.setupAgentMail =
    lib.hm.dag.entryBetween [ "setupLaunchAgents" "reloadSystemd" ] [ "activateAgentPlugins" ]
      ''
        run mkdir -p -m 700 "${configDir}" "${config.xdg.dataHome}/mcp-agent-mail/git_mailbox_repo"
        # Keep setup's project-local .gitignore inside Agent Mail's config directory.
        run ${mail}/bin/am setup run --agent claude,codex --no-hooks \
          --project-dir "${configDir}" ${lib.escapeShellArgs endpoint}
      '';

  launchd.agents.mcp-agent-mail = lib.mkIf isDarwin {
    enable = true;
    config = {
      ProgramArguments = server;
      WorkingDirectory = configDir;
      RunAtLoad = true;
      KeepAlive.SuccessfulExit = false;
    };
  };

  systemd.user.services.mcp-agent-mail = lib.mkIf isLinux {
    Unit.Description = "MCP Agent Mail";
    Service = {
      ExecStart = lib.escapeShellArgs server;
      WorkingDirectory = configDir;
      Restart = "on-failure";
    };
    Install.WantedBy = [ "default.target" ];
  };
}
