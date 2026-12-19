{
  lib,
  stdenv,
  fetchFromGitHub,
  lean4,
  nix-update-script,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "lean-fmt";
  version = "4.35.0";

  src = fetchFromGitHub {
    owner = "jcreinhold";
    repo = "lean-fmt";
    rev = "v${finalAttrs.version}";
    hash = "sha256-jIgeAE5km36uFre/EPymroFNSt2ixM7v7qrM13QBD7g=";
  };

  nativeBuildInputs = [ lean4 ];
  buildPhase = ''
    runHook preBuild
    # The formatter loads .olean files from the matching Lean toolchain.
    test "$(cat lean-toolchain)" = "leanprover/lean4:v${lean4.version}"
    lake build lean-fmt
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    install -Dm755 .lake/build/bin/lean-fmt "$out/bin/lean-fmt"
    runHook postInstall
  '';

  passthru.updateScript = nix-update-script {
    extraArgs = [ "--version-regex=^v(${lib.escapeRegex lean4.version}(?:-fmt\\.[0-9]+)?)$" ];
  };

  meta = {
    description = "Formatter and linter for Lean 4";
    homepage = "https://github.com/jcreinhold/lean-fmt";
    license = lib.licenses.asl20;
    mainProgram = "lean-fmt";
    platforms = lean4.meta.platforms;
  };
})
