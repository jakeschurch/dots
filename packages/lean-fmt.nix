{
  lib,
  stdenv,
  fetchurl,
  pkgs,
  nix-update-script,
}:
let
  lean4 = if stdenv.hostPlatform.system == "aarch64-darwin" then pkgs.lean4-bin else pkgs.lean4;
in
stdenv.mkDerivation (finalAttrs: {
  pname = "lean-fmt";
  version = "4.37.0";

  # Hash the archive before extraction. tests/Lsp and tests/lsp merge on case-insensitive filesystems.
  src = fetchurl {
    url = "https://github.com/jcreinhold/lean-fmt/archive/refs/tags/v${finalAttrs.version}.tar.gz";
    hash = "sha256-6kAgrP9vmwKpf6/PXGKZE2i8ch1WAyXnUB4WSr0Yx0Y=";
  };

  # shortcut: rebuild the 4.37.0 sources with Lean 4.37.1 until a matching release exists.
  postPatch = lib.optionalString (finalAttrs.version == "4.37.0" && lean4.version == "4.37.1") ''
    substituteInPlace lean-toolchain --replace-fail '4.37.0' '4.37.1'
  '';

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
    extraArgs = [
      "--version-regex=^v(${
        lib.optionalString (lean4.version == "4.37.1") "4\\.37\\.0|"
      }${lib.escapeRegex lean4.version}(?:-fmt\\.[0-9]+)?)$"
    ];
  };

  meta = {
    description = "Formatter and linter for Lean 4";
    homepage = "https://github.com/jcreinhold/lean-fmt";
    license = lib.licenses.asl20;
    mainProgram = "lean-fmt";
    platforms = lean4.meta.platforms;
  };
})
