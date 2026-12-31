{ flake, pkgs, ... }:
{
  home.packages =
    with pkgs;
    [
      flake.inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.chatgpt
      pngpaste
    ]
    ++ lib.optionals (stdenv.hostPlatform.system == "aarch64-darwin") [
      lean4-bin
      lean-fmt
    ];

  launchd.agents.sudo-session = {
    enable = true;
    config = {
      KeepAlive = true;
      LimitLoadToSessionType = "Aqua";
      ProgramArguments = [
        "${pkgs.python3}/bin/python3"
        "-I"
        "-c"
        ''
          import signal
          import subprocess

          # Also clear at login in case the last logout skipped SIGTERM.
          stop = {signal.SIGTERM}
          signal.pthread_sigmask(signal.SIG_BLOCK, stop)
          subprocess.run(["/usr/bin/sudo", "-K"], check=True)
          signal.sigwait(stop)
          subprocess.run(["/usr/bin/sudo", "-K"], check=True)
        ''
      ];
    };
  };

  launchd.agents.raycast = {
    enable = true;
    config = {
      ProgramArguments = [
        "/usr/bin/open"
        "-g"
        "-a"
        "/Applications/Raycast.app"
      ];
      RunAtLoad = true;
      LimitLoadToSessionType = "Aqua";
    };
  };

  imports = [
    ./aerospace.nix
  ];
}
