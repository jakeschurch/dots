{
  vimUtils,
  fetchFromGitHub,
  nix-update-script,
}:

vimUtils.buildVimPlugin {
  pname = "presenting-nvim";
  version = "0.1.0-unstable-2026-10-25";

  src = fetchFromGitHub {
    owner = "sotte";
    repo = "presenting.nvim";
    rev = "1b3cbf2ad1b1684a80f42bee368f2f1848aef6d3";
    sha256 = "sha256-7axVpL0rKMjn0tpV8dKUagROTxLUgM138aszmLXhWsg=";
  };

  doCheck = false;
  postInstall = "rm -rf $out/test $out/tests $out/spec";

  passthru.updateScript = nix-update-script { extraArgs = [ "--version=branch" ]; };
}
