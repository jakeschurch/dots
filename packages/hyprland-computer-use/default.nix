{
  lib,
  rustPlatform,
  makeBinaryWrapper,
  grim,
  hyprland,
  socat,
  wlrctl,
  wtype,
}:
let
  programs = [
    grim
    hyprland
    socat
    wlrctl
    wtype
  ];
in
rustPlatform.buildRustPackage {
  pname = "hyprland-computer-use";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./Cargo.toml
      ./Cargo.lock
      ./src
    ];
  };
  cargoLock.lockFile = ./Cargo.lock;
  nativeBuildInputs = [ makeBinaryWrapper ];
  postFixup = ''
    wrapProgram "$out/bin/hyprland-computer-use" --set PATH "${lib.makeBinPath programs}"
  '';
  meta = {
    mainProgram = "hyprland-computer-use";
    platforms = lib.platforms.linux;
  };
}
