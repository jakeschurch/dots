{ pkgs }:
let
  # Meeting Bar 0.1.4 copies the whole synced calendar on every agenda redraw.
  source = pkgs.fetchzip {
    url = "https://codeload.github.com/noctalia-dev/community-plugins/tar.gz/2aa247e8fcfee57e520048e02eca3e33dfebfe67";
    extension = "tar.gz";
    hash = "sha256-cJDeFpjLFszUTJ5JPPT2T3RWjtG10Vxiuc1Yy/8shgM=";
  };
in
pkgs.runCommand "noctalia-meeting-bar"
  {
    nativeBuildInputs = [
      pkgs.lua5_4
      pkgs.patch
    ];
  }
  ''
    cp -r ${source}/meeting-bar .
    chmod -R u+w meeting-bar
    patch -p1 < ${./meeting-bar.patch}
    TZDIR=${pkgs.tzdata}/share/zoneinfo TZ=America/New_York lua meeting-bar/tests/behavior.lua
    mkdir -p "$out/meeting-bar"
    cp -r meeting-bar/{plugin.toml,*.luau,translations,thumbnail.webp} "$out/meeting-bar/"
  ''
