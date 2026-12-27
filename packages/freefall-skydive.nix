{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  writeShellScript,
  libgbm,
  libopus,
  libxcb,
  libxkbcommon,
  pipewire,
  wayland,
  libGL,
  grim,
  wtype,
  fuzzel,
  pulseaudio,
  espeak-ng,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "freefall-skydive";
  version = "0.19.0";

  src = fetchurl {
    url = "https://github.com/colonelpanic8/freefall/releases/download/v${finalAttrs.version}/freefall-v${finalAttrs.version}-linux-x86_64.tar.gz";
    hash = "sha256-qfq+gwD0CfFY/ESnwIpoVamU31bQPsGkVBiNfTwLm14=";
  };

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];
  buildInputs = [
    libgbm
    libopus
    libxcb
    libxkbcommon
    pipewire
    stdenv.cc.cc.lib
  ];
  runtimeDependencies = [
    wayland
    libGL
  ];

  installPhase = ''
    runHook preInstall
    install -Dt "$out/bin" freefall freefall-rtc freefall-wayland
    install -Dm644 freefall.desktop -t "$out/share/applications"
    install -Dm644 freefall.svg -t "$out/share/icons/hicolor/scalable/apps"
    install -Dm644 io.github.colonelpanic8.freefall.appdata.xml -t "$out/share/metainfo"
    install -Dm644 LICENSE Inter-LICENSE.txt -t "$out/share/licenses/freefall"
    runHook postInstall
  '';

  postFixup = ''
    # The input worker lives only while Freefall is controlling the desktop.
    mv "$out/bin/freefall-wayland" "$out/bin/.freefall-wayland"
    ln -s ${writeShellScript "freefall-wayland" ''
      if [[ -S "''${UMBRIEL_SOCKET:-}" ]] && umbriel msg effect-cursor-set glow >/dev/null; then
        trap 'umbriel msg effect-cursor-reset >/dev/null' EXIT
        umbriel msg cursor-show >/dev/null
      fi
      "''${0%/*}/.freefall-wayland" "$@"
    ''} "$out/bin/freefall-wayland"
    wrapProgram "$out/bin/freefall" \
      --prefix PATH : "$out/bin:${
        lib.makeBinPath [
          grim
          wtype
          fuzzel
          pulseaudio
          espeak-ng
        ]
      }"
  '';

  meta = {
    description = "Unofficial desktop client for OpenAI Skydive";
    homepage = "https://github.com/colonelpanic8/freefall";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "freefall";
    platforms = [ "x86_64-linux" ];
  };
})
