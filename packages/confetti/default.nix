{
  lib,
  python3Packages,
  wrapGAppsHook3,
  gobject-introspection,
  gtk3,
  gtk-layer-shell,
}:

# Click-through confetti burst on a wlr-layer-shell overlay (Hyprland).
# Usage: confetti [duration-seconds] [top|center|cannons]
python3Packages.buildPythonApplication {
  pname = "confetti";
  version = "0.1.0";
  pyproject = false;

  src = ./confetti.py;
  dontUnpack = true;

  nativeBuildInputs = [
    wrapGAppsHook3
    gobject-introspection
  ];
  buildInputs = [
    gtk3
    gtk-layer-shell
  ];
  dependencies = with python3Packages; [
    pygobject3
    pycairo
  ];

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
