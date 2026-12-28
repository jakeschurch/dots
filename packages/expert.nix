{
  lib,
  python3,
  stdenvNoCC,
  fetchurl,
}:
let
  binaries = {
    aarch64-darwin = {
      name = "expert_darwin_arm64";
      hash = "sha256-L61SUfD5xCnGgzpUG0lcsrxZKrtzxvhckocfkXUnEIU=";
    };
    aarch64-linux = {
      name = "expert_linux_arm64";
      hash = "sha256-5EtLqI5q6hwETD++4JXOzwIZ9Xm1tfgvTcXuNBx31GI=";
    };
    x86_64-linux = {
      name = "expert_linux_amd64";
      hash = "sha256-Z+CvbO6mIJBVU42yS5Nsbo3BiyHMgXVqxAO71chwjXA=";
    };
  };
  binary = binaries.${stdenvNoCC.hostPlatform.system};
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "expert";
  version = "0.2.7";

  src = fetchurl {
    url = "https://github.com/expert-lsp/expert/releases/download/v${finalAttrs.version}/${binary.name}";
    inherit (binary) hash;
  };

  dontUnpack = true;
  dontFixup = true;
  installPhase = ''
    install -Dm755 "$src" "$out/bin/expert"
  '';

  passthru.updateScript = [
    "${python3}/bin/python3"
    "${../lib/update-release.py}"
    "expert"
    "expert-lsp/expert"
    "v"
    (builtins.toJSON (
      lib.mapAttrsToList (_: a: [
        a.hash
        "${a.name}"
      ]) binaries
    ))
  ];

  meta = {
    description = "Elixir language server";
    homepage = "https://github.com/expert-lsp/expert";
    license = lib.licenses.asl20;
    mainProgram = "expert";
    platforms = builtins.attrNames binaries;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
