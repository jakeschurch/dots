{
  vimUtils,
  fetchFromGitHub,
  nix-update-script,
}:

vimUtils.buildVimPlugin {
  pname = "add-subtract-ex-nvim";
  version = "0.5.0-unstable-2026-10-01";

  src = fetchFromGitHub {
    owner = "DRoma82";
    repo = "add-subtract-ex.nvim";
    rev = "e48e451cdee01b173220f98cb47cfe730d96dc88";
    hash = "sha256-kd0z3eipr5xcmAmrWjesfBiMsn9rmCoLzbD8OiHysMk=";
  };

  doCheck = false;
  postInstall = "rm -rf $out/tests $out/assets";

  passthru.updateScript = nix-update-script { extraArgs = [ "--version=branch" ]; };
}
