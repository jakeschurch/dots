{
  lib,
  rustPlatform,
  fetchurl,
  nasm,
  pkg-config,
  libdrm,
  makeFontsConf,
  dejavu_fonts,
  makeWrapper,
  writeShellScript,
  libgbm,
  libopus,
  libxcb,
  libxkbcommon,
  pipewire,
  wayland,
  libGL,
  libx11,
  libxcursor,
  libxi,
  libxrandr,
  grim,
  wtype,
  fuzzel,
  pulseaudio,
  espeak-ng,
  ffmpeg,
  whisper-cpp,
  coreutils,
  curl,
}:
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "freefall-skydive";
  version = "0.19.0";

  src = fetchurl {
    name = "freefall-${finalAttrs.version}.tar.gz";
    url = "https://codeload.github.com/colonelpanic8/freefall/tar.gz/refs/tags/v${finalAttrs.version}";
    hash = "sha256-mY4IoJeKEej5Y5b6R68kWw+xLRwIbJv28ZOXXM53XG0=";
  };

  patches = [
    ./captions.patch
    ./local.patch
  ];
  postPatch = ''
    cp ${./local.rs} src/local.rs
  '';
  cargoHash = "sha256-/r1ivhIaVOdyMg8I65JEf3hksNoJiXyVUAY3WYqFySg=";
  FONTCONFIG_FILE = makeFontsConf { fontDirectories = [ dejavu_fonts ]; };
  nativeBuildInputs = [
    nasm
    pkg-config
    rustPlatform.bindgenHook
    makeWrapper
  ];
  buildInputs = [
    libdrm
    libgbm
    libopus
    libxcb
    libxkbcommon
    pipewire
    wayland
    libGL
  ];
  preCheck = ''
    export LD_LIBRARY_PATH="${lib.makeLibraryPath [ wayland ]}"
  '';
  postInstall = ''
    install -Dm644 packaging/freefall.desktop -t "$out/share/applications"
    install -Dm644 packaging/freefall.svg -t "$out/share/icons/hicolor/scalable/apps"
    install -Dm644 packaging/io.github.colonelpanic8.freefall.appdata.xml -t "$out/share/metainfo"
    install -Dm644 LICENSE src/brand/inter/Inter-LICENSE.txt -t "$out/share/licenses/freefall"
  '';

  postFixup = ''
    ln -s ${writeShellScript "freefall-local" ''
      export PATH="${
        lib.makeBinPath [
          coreutils
          curl
        ]
      }:$PATH"
      ${builtins.readFile ./local.sh}
    ''} "$out/bin/freefall-local"
    ln -s ${writeShellScript "freefall-dictate" ''
      export PATH="${
        lib.makeBinPath [
          coreutils
          ffmpeg
          whisper-cpp
        ]
      }:$PATH"
      ${builtins.readFile ./dictate.sh}
    ''} "$out/bin/freefall-dictate"
    # The input worker lives only while Freefall is controlling the desktop.
    mv "$out/bin/freefall-wayland" "$out/bin/.freefall-wayland"
    ln -s ${writeShellScript "freefall-wayland" ''
      export LD_LIBRARY_PATH="${lib.makeLibraryPath [ wayland ]}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
      if [[ -S "''${UMBRIEL_SOCKET:-}" ]] && umbriel msg effect-cursor-set glow >/dev/null; then
        trap 'umbriel msg effect-cursor-reset >/dev/null' EXIT
        umbriel msg cursor-show >/dev/null
      fi
      "''${0%/*}/.freefall-wayland" "$@"
    ''} "$out/bin/freefall-wayland"
    wrapProgram "$out/bin/freefall" \
      --suffix LD_LIBRARY_PATH : "${
        lib.makeLibraryPath [
          wayland
          libGL
          libx11
          libxcb
          libxcursor
          libxi
          libxrandr
          libxkbcommon
        ]
      }" \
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
    mainProgram = "freefall";
    platforms = [ "x86_64-linux" ];
  };
})
