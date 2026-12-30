{
  lib,
  python3,
  fetchurl,
  autoPatchelfHook,
  stdenv,
  versionCheckHook,
}:
let
  archives = {
    aarch64-darwin = {
      target = "aarch64-apple-darwin";
      hash = "sha256-H6hf+hV4tZedJQ8u865LL8aucwzVDISBV1Xt2HuBrU0=";
    };
    aarch64-linux = {
      target = "aarch64-unknown-linux-gnu";
      hash = "sha256-XgEG23mEM+FT6yjkq8oW3OvNuZjmBpuoe2+iql18nZM=";
    };
    x86_64-linux = {
      target = "x86_64-unknown-linux-musl";
      hash = "sha256-MLOGYwSybRRCjOD4XTTkIqymmVGfEZbsL1j73NuefM0=";
    };
  };
  archive = archives.${stdenv.hostPlatform.system};
  needsPatch = stdenv.hostPlatform.system == "aarch64-linux";
in
stdenv.mkDerivation (finalAttrs: {
  pname = "mcp-agent-mail";
  version = "0.3.41";

  src = fetchurl {
    url = "https://github.com/Dicklesworthstone/mcp_agent_mail_rust/releases/download/v${finalAttrs.version}/mcp-agent-mail-${archive.target}.tar.xz";
    inherit (archive) hash;
  };

  sourceRoot = ".";
  nativeBuildInputs = lib.optional needsPatch autoPatchelfHook;
  dontFixup = !needsPatch;
  installPhase = ''
    runHook preInstall
    install -Dm755 -t "$out/bin" am mcp-agent-mail
    install -Dm644 LICENSE "$out/share/licenses/mcp-agent-mail/LICENSE"
    runHook postInstall
  '';

  doInstallCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
  nativeInstallCheckInputs = [ versionCheckHook ];

  passthru.updateScript = [
    "${python3}/bin/python3"
    "${../lib/update-release.py}"
    "mcp-agent-mail"
    "Dicklesworthstone/mcp_agent_mail_rust"
    "v"
    (builtins.toJSON (
      lib.mapAttrsToList (_: a: [
        a.hash
        "mcp-agent-mail-${a.target}.tar.xz"
      ]) archives
    ))
  ];

  meta = {
    description = "Messaging and file reservations for coding agents";
    homepage = "https://github.com/Dicklesworthstone/mcp_agent_mail_rust";
    license = lib.licenses.unfree;
    mainProgram = "mcp-agent-mail";
    platforms = builtins.attrNames archives;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
