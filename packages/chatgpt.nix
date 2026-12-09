{
  lib,
  stdenv,
  fetchurl,
  writeShellApplication,
  curl,
  gawk,
  gnused,
  nix,
  autoPatchelfHook,
  makeWrapper,
  xz,
  alsa-lib,
  at-spi2-atk,
  cairo,
  cups,
  dbus,
  expat,
  glib,
  gtk3,
  libdrm,
  libGL,
  libnotify,
  libpulseaudio,
  libusb1,
  libxkbcommon,
  mesa,
  nspr,
  nss,
  pango,
  bubblewrap,
  git,
  systemd,
  tpm2-tss,
  libX11,
  libXcomposite,
  libXdamage,
  libXext,
  libXfixes,
  libXrandr,
}:
let
  debBase = "https://persistent.oaistatic.com/codex-app-prod/linux/deb";
in
stdenv.mkDerivation (finalAttrs: {
  pname = "chatgpt";
  version = "26.1123.101703";

  src = fetchurl {
    name = "chatgpt_amd64.deb";
    url = "${debBase}/pool/main/c/chatgpt/chatgpt_${finalAttrs.version}_amd64.deb";
    hash = "sha256-lun+GgfX2Bj7p/0BZFpf+OxKm8cXy3ICjN9YbZj/pzE=";
  };

  passthru.updateScript = [
    (lib.getExe (writeShellApplication {
      name = "update-chatgpt";
      runtimeInputs = [
        curl
        gawk
        gnused
        nix
      ];
      text = ''
        release=$(curl -fsSL "${debBase}/dists/stable/main/binary-amd64/Packages" |
          awk '
            /^Package: / { chatgpt = ($2 == "chatgpt") }
            chatgpt && /^Version: / { version = $2 }
            chatgpt && /^Filename: / { filename = $2 }
            chatgpt && /^SHA256: / { print version, filename, $2 }
          ')
        read -r version filename sha256 <<< "$release"
        if [[ "$release" == *$'\n'* || ! "$version" =~ ^[0-9]+(\.[0-9]+)+$ ||
              "$filename" != "pool/main/c/chatgpt/chatgpt_''${version}_amd64.deb" ||
              ! "$sha256" =~ ^[0-9a-f]{64}$ ]]; then
          echo "Unexpected ChatGPT package metadata" >&2
          exit 1
        fi

        hash=$(nix hash convert --hash-algo sha256 --to sri "$sha256")
        sed -i -E \
          -e "s|^  version = \"[^\"]+\";|  version = \"$version\";|" \
          -e "s|^    hash = \"sha256-[^\"]+\";|    hash = \"$hash\";|" \
          packages/chatgpt.nix
        nix build --no-link .#chatgpt
      '';
    }))
  ];

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
    xz
  ];

  buildInputs = [
    alsa-lib
    at-spi2-atk
    cairo
    cups
    dbus
    expat
    glib
    gtk3
    libdrm
    libGL
    libnotify
    libpulseaudio
    libusb1
    libxkbcommon
    mesa
    nspr
    nss
    pango
    stdenv.cc.cc
    systemd
    tpm2-tss
    libX11
    libXcomposite
    libXdamage
    libXext
    libXfixes
    libXrandr
  ];

  # The upstream Electron bundle contains fallback Qt 5/6 shims plus musl Node
  # addons alongside the glibc addons used on NixOS. Neither set can resolve on
  # a glibc-based NixOS system, and neither is loaded at runtime.
  autoPatchelfIgnoreMissingDeps = [
    "libQt5Core.so.5"
    "libQt5Gui.so.5"
    "libQt5Widgets.so.5"
    "libQt6Core.so.6"
    "libQt6Gui.so.6"
    "libQt6Widgets.so.6"
    "libc.musl-x86_64.so.1"
  ];

  unpackPhase = ''
    ar x "$src"
    tar -xJf data.tar.xz
  '';

  # autoPatchelf moves PT_INTERP beyond detect-libc's 2 KiB scan. Its
  # process.report fallback trips Electron's CFI, so use the glibc watcher.
  postPatch = ''
    sed -i "s|const family = familySync();|const family = 'glibc'     ;|" \
      usr/lib/chatgpt/resources/app.asar
  '';

  installPhase = ''
    mkdir -p "$out"
    cp -R usr/lib "$out/lib"
    cp -R usr/share "$out/share"

    mkdir -p "$out/bin"
    makeWrapper "$out/lib/chatgpt/codex-launcher" "$out/bin/chatgpt" \
      --prefix PATH : ${
        lib.makeBinPath [
          bubblewrap
          git
        ]
      }

    substituteInPlace "$out/share/applications/chatgpt.desktop" \
      --replace-fail "Exec=chatgpt" "Exec=$out/bin/chatgpt"
  '';

  meta = {
    description = "ChatGPT desktop application";
    homepage = "https://developers.openai.com/codex/linux/linux-app";
    license = lib.licenses.unfree;
    mainProgram = "chatgpt";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
