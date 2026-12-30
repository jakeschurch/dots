{
  flake,
  ...
}:
let
  inherit (flake) inputs;
  inherit (inputs) self;

  packages = self + /packages;
in
self: super:
let
  # Auto-import all packages from the packages directory
  # TODO: Upstream this to nixos-unified?
  entries = builtins.readDir packages;

  # Convert directory entries to package definitions
  makePackage =
    name: type:
    let
      # Remove .nix extension for package name
      pkgName =
        if type == "regular" && builtins.match ".*\\.nix$" name != null then
          builtins.replaceStrings [ ".nix" ] [ "" ] name
        else
          name;
    in
    {
      name = pkgName;
      value = self.callPackage (packages + "/${name}") { };
    };

  # Import everything in packages directory
  packageOverlays = builtins.listToAttrs (
    builtins.attrValues (builtins.mapAttrs makePackage entries)
  );
in
{

  lib =
    super.lib
    // (import ../lib {
      inherit inputs;
      pkgs = super;
    });

  inherit (inputs) lexical-lsp;
  inherit (inputs.nixpkgs) narHash;

  VimPlugins.blink-pairs = inputs.blink-pairs;

  mcp-hub = inputs.mcp-hub.packages.${super.stdenv.hostPlatform.system}.default;
  neovim-nightly = inputs.neovim-nightly-overlay.packages.${super.stdenv.hostPlatform.system}.default;
  bun2nix = inputs.bun2nix.packages.${super.stdenv.hostPlatform.system}.default;

  nur = import inputs.nur {
    nurpkgs = super;
    pkgs = super;
  };

  # shortcut: remove when nixpkgs checks the distribution built from gitlint-core.
  gitlint = super.gitlint.overrideAttrs { pname = "gitlint-core"; };

  # IOSurfaceRef is already a pointer. gfxstream 0.1.2 adds a second level of indirection.
  gfxstream = super.gfxstream.overrideAttrs (old: {
    postPatch =
      (old.postPatch or "")
      + super.lib.optionalString super.stdenv.hostPlatform.isDarwin ''
        substituteInPlace host/gl/glestranslator/EGL/MacNative.m \
          --replace-fail 'IOSurfaceRef* surface = (IOSurfaceRef*)iosurface;' 'IOSurfaceRef surface = iosurface;'
      '';
  });

  # shortcut: stale time 1.14/Cabal-syntax 3.14 bounds; remove when nixpkgs fixes hadolint's dependencies.
  hadolint = super.hadolint.override {
    language-docker = super.haskell.lib.doJailbreak super.haskellPackages.language-docker;
    spdx = super.haskell.lib.doJailbreak super.haskellPackages.spdx;
  };

  # mux::tab::adjust_{x,y}_size spin forever when a window shrinks past the
  # point where every stacked pane is already 1 cell, freezing the GUI main
  # thread (AeroSpace frame changes trigger it). Bail out when nothing can
  # shrink. Upstream: https://github.com/wezterm/wezterm/issues/7765
  wezterm = super.wezterm.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./wezterm-resize-hang.patch ];
    # Bundled Cairo passes these cache slots to an atomic helper that takes void **.
    postPatch =
      (old.postPatch or "")
      + super.lib.optionalString super.stdenv.hostPlatform.isDarwin ''
        substituteInPlace deps/cairo/cairo/src/cairo-image-source.c \
          --replace-fail 'static pixman_image_t *__pixman_' 'static void *__pixman_'
      '';
  });

  # Pin claude-code ahead of nixpkgs. Version and checksums live in
  # claude-code.json; refresh them with `bin/update-claude-code` (stable channel
  # by default, `bin/update-claude-code latest` or an explicit version too).
  claude-code = super.claude-code.overrideAttrs (
    _old:
    let
      pin = builtins.fromJSON (builtins.readFile ./claude-code.json);
      inherit (pin) version;
      platformKey = "${super.stdenv.hostPlatform.node.platform}-${super.stdenv.hostPlatform.node.arch}";
      inherit (pin) checksums;
    in
    {
      inherit version;
      src = super.fetchurl {
        url = "https://downloads.claude.ai/claude-code-releases/${version}/${platformKey}/claude";
        sha256 = checksums.${platformKey};
      };
    }
  );
}
// packageOverlays
