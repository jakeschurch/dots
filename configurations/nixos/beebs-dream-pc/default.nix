{ flake, ... }:
{
  imports = [
    flake.self.nixosModules.mouse-desktop
    flake.inputs.sops-nix.nixosModules.sops
    ./hardware.nix
    ./storage.nix
    ./access.nix
    ./preferences.nix
  ];

  profiles.noctalia.enable = true;
  profiles.plasma.enable = false;
  services.displayManager.noctalia-greeter.passwordlessSyncUsers = [ "lauren" ];
  environment.etc."xdg/noctalia/lockscreen.toml".source = ./lockscreen.toml;
  environment.etc."xdg/noctalia/wallpaper.toml".text = ''
    [wallpaper.default]
    path = "${./wallpaper.jpg}"
  '';

  nixpkgs.hostPlatform = "x86_64-linux";
  nixpkgs.config.allowUnfree = true;
  networking.hostName = "beebs-dream-pc";
  time.timeZone = "America/New_York";
  system.stateVersion = "26.11";
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
}
