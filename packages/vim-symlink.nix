{
  vimUtils,
  fetchFromGitHub,
  nix-update-script,
}:

vimUtils.buildVimPlugin {
  pname = "vim-symlink";
  version = "1.0.0-unstable-2026-11-22";

  src = fetchFromGitHub {
    owner = "aymericbeaumet";
    repo = "vim-symlink";
    rev = "5a3dd1b2d561b588fb83ac4792b049f38ff72f6c";
    sha256 = "sha256-R3ybfrwiCFFfdgMcjt77DuS3O4zIVurryHcnq7j9DQk=";
  };

  doCheck = false;
  postInstall = "rm -rf $out/test $out/tests $out/spec";

  passthru.updateScript = nix-update-script { extraArgs = [ "--version=branch" ]; };
}
