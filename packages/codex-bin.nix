{
  lib,
  python3,
  stdenvNoCC,
  fetchurl,
  installShellFiles,
  versionCheckHook,
}:
let
  platform = stdenvNoCC.hostPlatform.system;
  archives = {
    aarch64-darwin = {
      target = "aarch64-apple-darwin";
      hash = "sha256-X5f30Awi3ngjv9LaVWGg92xER0m3sJF/1v+qM4MZNLE=";
    };
    aarch64-linux = {
      target = "aarch64-unknown-linux-musl";
      hash = "sha256-u5b7aYlOAEcjPLEWojHLFASMSCRd06eMxBM5JeXFgNg=";
    };
    x86_64-linux = {
      target = "x86_64-unknown-linux-musl";
      hash = "sha256-LLi8w5KrfVoY52e71zUPvYjUma2iXWunuq8z3BC3DLI=";
    };
  };
  archive = archives.${platform};
  canExecute = stdenvNoCC.buildPlatform.canExecute stdenvNoCC.hostPlatform;
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "codex-bin";
  version = "0.180.0";

  src = fetchurl {
    url = "https://github.com/openai/codex/releases/download/rust-v${finalAttrs.version}/codex-package-${archive.target}.tar.gz";
    inherit (archive) hash;
  };

  sourceRoot = ".";
  dontConfigure = true;
  dontBuild = true;
  # Keep the upstream bundle's signatures and resource checksums intact.
  dontFixup = true;
  nativeBuildInputs = [ installShellFiles ];

  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    cp -R bin codex-package.json codex-path codex-resources "$out/"
    runHook postInstall
  '';

  postInstall = lib.optionalString canExecute ''
    installShellCompletion --cmd codex \
      --bash <("$out/bin/codex" completion bash) \
      --fish <("$out/bin/codex" completion fish) \
      --zsh <("$out/bin/codex" completion zsh)
  '';

  doInstallCheck = canExecute;
  nativeInstallCheckInputs = [ versionCheckHook ];

  passthru.updateScript = [
    "${python3}/bin/python3"
    "${../lib/update-release.py}"
    "codex-bin"
    "openai/codex"
    "rust-v"
    (builtins.toJSON (
      lib.mapAttrsToList (_: a: [
        a.hash
        "codex-package-${a.target}.tar.gz"
      ]) archives
    ))
  ];

  meta = {
    description = "OpenAI Codex CLI";
    homepage = "https://github.com/openai/codex";
    license = lib.licenses.asl20;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "codex";
    platforms = builtins.attrNames archives;
  };
})
