{ flake, ... }:
{
  imports = [ flake.inputs.nix-homebrew.darwinModules.nix-homebrew ];

  nix-homebrew = {
    enable = true;
    user = flake.config.me.username;
    autoMigrate = true;
  };

  homebrew = {
    enable = true;
    onActivation = {
      cleanup = "none";
      autoUpdate = true;
      upgrade = false;
    };

    brews = [
      "detect-secrets"
      "gettext"
      "openssl"
    ];

    casks = [
      "etcher"
      # macOS uses the cask; home/all/programs/ssh.nix installs the Linux app.
      "bitwarden"
      "caffeine"
      # "moonlight"
      "wifiman"
      # "google-chrome"
      "notion"
      "notion-calendar"
      "postman"
      "raycast"
      "rex-app"
      "spotify"
      # "steam"
      "yubico-authenticator"
    ];
  };
}
