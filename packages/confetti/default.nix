{
  lib,
  python3Packages,
  wrapGAppsHook4,
  gobject-introspection,
  gtk4,
  gtk4-layer-shell,
}:

# Click-through confetti burst on a wlr-layer-shell overlay (Hyprland).
# GTK4 + GtkSnapshot: frames are rendered on the GPU by GSK (GL/Vulkan),
# not rasterized with Cairo on the CPU.
# Usage: confetti [duration-seconds] [top|center|cannons]
python3Packages.buildPythonApplication {
  pname = "confetti";
  version = "0.2.0";
  pyproject = false;

  src = ./confetti.py;
  dontUnpack = true;

  nativeBuildInputs = [
    wrapGAppsHook4
    gobject-introspection
  ];
  buildInputs = [
    gtk4
    gtk4-layer-shell
  ];
  dependencies = with python3Packages; [
    pygobject3
    pycairo
  ];

  # Single wrapper: gapps env (typelibs, schemas) + python env + preload.
  dontWrapGApps = true;
  # gtk4-layer-shell must load before libwayland-client; from Python the
  # only reliable way is LD_PRELOAD.
  preFixup = ''
    makeWrapperArgs+=(
      "''${gappsWrapperArgs[@]}"
      --prefix LD_PRELOAD : ${lib.getLib gtk4-layer-shell}/lib/libgtk4-layer-shell.so
    )
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 $src $out/bin/confetti
    runHook postInstall
  '';

  meta = {
    description = "Confetti burst overlay for wlroots/Hyprland desktops";
    platforms = lib.platforms.linux;
    mainProgram = "confetti";
  };
}
