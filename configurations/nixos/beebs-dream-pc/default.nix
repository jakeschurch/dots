{ flake, pkgs, ... }:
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
  environment.systemPackages = with pkgs; [
    apple-cursor
    banana-cursor
    bibata-cursors
    bibata-cursors-translucent
    borealis-cursors
    breeze-hacked-cursor-theme
    capitaine-cursors
    capitaine-cursors-themed
    catppuccin-cursors.mochaMauve
    catppuccin-cursors.lattePink
    chatgpt
    codex
    (makeDesktopItem {
      name = "codex";
      desktopName = "Codex";
      exec = "${kdePackages.konsole}/bin/konsole -e ${codex}/bin/codex";
      icon = "chatgpt";
      categories = [ "Development" ];
    })
    colloid-cursors
    comixcursors.Opaque_Black
    everforest-cursors
    fuchsia-cursor
    google-cursor
    graphite-cursors
    gruppled-black-cursors
    gruppled-white-cursors
    jagex-launcher
    layan-cursors
    lyra-cursors
    maplestory-cursor
    material-cursors
    nightdiamond-cursors
    nordzy-cursor-theme
    numix-cursor-theme
    openzone-cursors
    oreo-cursors-plus
    phinger-cursors
    pokemon-cursor
    posy-cursors
    quintom-cursor-theme
    rose-pine-cursor
    simp1e-cursors
    vimix-cursors
    volantes-cursors
    whitesur-cursors
    xcursor-pro
  ];
  services.displayManager.noctalia-greeter.passwordlessSyncUsers = [ "lauren" ];
  environment.etc."xdg/noctalia/idle.toml".text = ''
    [idle.behavior.suspend]
    enabled = true
    timeout = 1800
    action = "lock_and_suspend"
  '';
  environment.etc."xdg/noctalia/lockscreen.toml".source = ./lockscreen.toml;
  environment.etc."xdg/noctalia/wallpaper.toml".text = ''
    [wallpaper.default]
    path = "${./wallpaper.jpg}"
  '';

  nixpkgs.hostPlatform = "x86_64-linux";
  nixpkgs.config.allowUnfree = true;
  nixpkgs.overlays = [ flake.self.overlays.flit-3 ];
  networking.hostName = "beebs-dream-pc";
  time.timeZone = "America/New_York";
  system.stateVersion = "26.11";
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
}
