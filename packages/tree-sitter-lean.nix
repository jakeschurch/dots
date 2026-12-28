{
  lib,
  fetchFromGitHub,
  tree-sitter,
  nix-update-script,
}:
tree-sitter.buildGrammar {
  language = "lean";
  version = "0.2.0+unstable-2026-12-01";

  src = fetchFromGitHub {
    owner = "Julian";
    repo = "tree-sitter-lean";
    rev = "eb87b4b1387e7962652075f5d1506119a8dfdea4";
    hash = "sha256-A0TfvO3C6X/9iqrONhIEFC2UFbDMKwlf4GQWNvHvdXs=";
  };

  passthru.updateScript = nix-update-script { extraArgs = [ "--version=branch" ]; };

  meta = {
    homepage = "https://github.com/Julian/tree-sitter-lean";
    license = lib.licenses.mit;
  };
}
