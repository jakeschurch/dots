{
  lib,
  stdenvNoCC,
  fetchurl,
  lean4,
  nix-update-script,
  zstd,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "lean4-bin";
  version = "4.37.1";

  src = fetchurl {
    url = "https://github.com/leanprover/lean4/releases/download/v${finalAttrs.version}/lean-${finalAttrs.version}-darwin_aarch64.tar.zst";
    hash = "sha256-DfYSOvf8dWvZ9WiK/r9wDxv2QS2ZflgbJ+NBr7RcinU=";
  };

  nativeBuildInputs = [ zstd ];
  dontFixup = true;
  # Keep Lean's bundled clang and linker off the user's PATH.
  installPhase = ''
    mkdir -p "$out/bin"
    cp -R . "$out/libexec"
    ln -s "$out"/libexec/bin/{lake,lean*} "$out/bin/"
  '';

  # Track the same release as Apollo's nixpkgs toolchain.
  passthru.updateScript = nix-update-script {
    extraArgs = [ "--version-regex=^v(${lib.escapeRegex lean4.version})$" ];
  };

  meta = {
    mainProgram = "lean";
    license = lib.licenses.asl20;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "aarch64-darwin" ];
  };
})
