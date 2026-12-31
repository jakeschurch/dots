{
  pkgs,
  config,
  osConfig ? {
    profiles.desktop.enable = false;
  },
  lib,
  ...
}:
let
  # GC accepts commas, semicolons and whitespace between supervisor environment names.
  socketOptIn = "(^|[,;[:space:]])SSH_AUTH_SOCK([,;[:space:]]|$)";
in
{
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;

    settings = {
      "artemis" = {
        Port = 22222;
        IdentityAgent = lib.mkIf osConfig.profiles.desktop.enable "~/.bitwarden-ssh-agent.sock";
      };

      "linux-builder" = {
        Hostname = "localhost";
        Port = 31022;
        User = "builder";
        IdentityFile = "/etc/nix/builder_ed25519";
        IdentitiesOnly = true;
        StrictHostKeyChecking = "accept-new";
      };

      # Forgejo over the LAN (forgejo-ssh LoadBalancer, vmetal
      # lib/apps/storage/forgejo.nix). git.jakeschurch.com has no SSH: off the
      # LAN, git goes over HTTPS with a PAT (programs/git/default.nix).
      "192.168.100.143" = {
        User = "git";
        IdentityFile = "${config.home.homeDirectory}/.ssh/id_apollo";
        IdentitiesOnly = true;
        StrictHostKeyChecking = "accept-new";
      };

      "10.*.*.*" = {
        ForwardAgent = true;
        StrictHostKeyChecking = "no";
        UserKnownHostsFile = "/dev/null";
      };

      "*" = {
        ForwardAgent = true;
        Compression = true;
        HashKnownHosts = false;
        ControlMaster = "no";
        StrictHostKeyChecking = "accept-new";
      };
    };
  };

  home.packages =
    with pkgs;
    [ bitwarden-cli ]
    # macOS gets the desktop app from Homebrew.
    ++ lib.optionals (pkgs.stdenv.hostPlatform.isLinux && osConfig.profiles.desktop.enable) [
      bitwarden-desktop
    ];

  programs.zsh.initContent = lib.optionalString osConfig.profiles.desktop.enable ''
    if [ -z "$SSH_CONNECTION" ]; then
      export SSH_AUTH_SOCK="${config.home.homeDirectory}/.bitwarden-ssh-agent.sock"
      ${lib.optionalString pkgs.stdenv.hostPlatform.isDarwin ''
        if [[ ! "$GC_SUPERVISOR_ENV" =~ '${socketOptIn}' ]]; then
          export GC_SUPERVISOR_ENV="''${GC_SUPERVISOR_ENV:+$GC_SUPERVISOR_ENV,}SSH_AUTH_SOCK"
        fi
      ''}
    fi
  '';

  programs.fish.shellInit = lib.optionalString osConfig.profiles.desktop.enable ''
    if test -z "$SSH_CONNECTION"
      set -gx SSH_AUTH_SOCK "$HOME/.bitwarden-ssh-agent.sock"
      ${lib.optionalString pkgs.stdenv.hostPlatform.isDarwin ''
        if not string match -rq '${socketOptIn}' -- "$GC_SUPERVISOR_ENV"
          set -gx GC_SUPERVISOR_ENV (string join --no-empty , -- "$GC_SUPERVISOR_ENV" SSH_AUTH_SOCK)
        end
      ''}
    end
  '';
}
