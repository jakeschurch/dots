# MX Control runs python3 directly, so it needs Solaar's HID++ modules and Gdk typelibs.
pkgs: packages:
with pkgs;
(python313.withPackages (
  ps:
  packages ps
  ++ lib.optionals stdenv.hostPlatform.isLinux [
    (ps.toPythonModule (solaar.override { python3Packages = ps; }))
  ]
)).override
  {
    # Solaar both vendors hid_parser and propagates python-hid-parser.
    ignoreCollisions = true;
    makeWrapperArgs = lib.optionals stdenv.hostPlatform.isLinux [
      "--prefix"
      "GI_TYPELIB_PATH"
      ":"
      (lib.makeSearchPath "lib/girepository-1.0" (
        map lib.getLib [
          gtk3
          pango
          gdk-pixbuf
          atk
          harfbuzz
          glib
          gobject-introspection
        ]
      ))
    ];
  }
