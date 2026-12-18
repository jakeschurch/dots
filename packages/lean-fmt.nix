{
  lib,
  stdenv,
  fetchFromGitHub,
  lean4,
}:
stdenv.mkDerivation {
  pname = "lean-fmt";
  inherit (lean4) version;

  # The formatter loads .olean files from the matching Lean toolchain.
  src =
    assert lean4.version == "4.35.0";
    fetchFromGitHub {
      owner = "jcreinhold";
      repo = "lean-fmt";
      rev = "57c2390e5c27afd4e89ff1c7e497bcee6c69addd";
      hash = "sha256-PP2HT4uzHaD/k1ZULF0xS4Rz1vRiq+JH8RZ7TMpQrag=";
    };

  nativeBuildInputs = [ lean4 ];
  buildPhase = ''
    runHook preBuild
    lake build lean-fmt
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    install -Dm755 .lake/build/bin/lean-fmt "$out/bin/lean-fmt"
    runHook postInstall
  '';

  meta = {
    description = "Formatter and linter for Lean 4";
    homepage = "https://github.com/jcreinhold/lean-fmt";
    license = lib.licenses.asl20;
    mainProgram = "lean-fmt";
    platforms = lean4.meta.platforms;
  };
}
