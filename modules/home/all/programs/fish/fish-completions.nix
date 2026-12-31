{
  pkgs,
  lib,
  packages,
  ...
}:
let
  inherit (pkgs) stdenv;

  mkFishCompletion =
    package:
    stdenv.mkDerivation rec {
      name = "${package.pname}-fish-completions";
      pname = package.meta.mainProgram or package.pname;
      inherit (package) version;

      nativeBuildInputs = [ package ];
      src = package;

      buildPhase = ''
        mkdir -p $out
        ${lib.getExe package} completion fish > $out/${pname}.fish
      '';

      patchPhase = false;

      meta = with lib; {
        description = pname;
        platforms = platforms.all;
      };
    };
in
map mkFishCompletion packages
