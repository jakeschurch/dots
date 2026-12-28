{
  lib,
  fetchFromGitHub,
  tree-sitter,
  nix-update-script,
}:
tree-sitter.buildGrammar {
  language = "lean";
  version = "0-unstable-2026-12-23";

  src = fetchFromGitHub {
    owner = "Julian";
    repo = "tree-sitter-lean";
    rev = "c7642ea8d749a4b03c836afeb339601426c9ab0b";
    hash = "sha256-t/JfHojWcLUqnsAyVqQ/vZdML4naB7OVRk/1RU9GZ08=";
  };

  passthru.updateScript = nix-update-script { extraArgs = [ "--version=branch" ]; };

  meta = {
    homepage = "https://github.com/Julian/tree-sitter-lean";
    license = lib.licenses.mit;
  };
}
