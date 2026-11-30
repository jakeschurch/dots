{
  pkgs ? import <nixpkgs> { },
}:

pkgs.buildGoModule rec {
  pname = "terragrunt-ls";
  version = "0.0.6-unstable-2026-11-30";

  src = pkgs.fetchFromGitHub {
    owner = "gruntwork-io";
    repo = "terragrunt-ls";
    rev = "20e8535892fb1e44fb52cf5c89c488629ab6b1d9";
    sha256 = "sha256-P6SOL8tTVm63KaogVxN6O88/lPN+0Vgf1/jN7hJ3DQA=";
  };

  vendorHash = "sha256-e/wkxm6phlbBB3fA4lgdI1hOgjaK6Uq5pB0zrHRgGAM=";

  subPackages = [ "." ];

  ldflags = [
    "-s"
    "-w"
  ];

  # Optional: add a check phase later once tests exist
  doCheck = false;

  passthru.updateScript = pkgs.nix-update-script {
    # No upstream releases yet; track default-branch commits.
    extraArgs = [ "--version=branch" ];
  };

  meta = with pkgs.lib; {
    description = "A language server for Terragrunt configuration files";
    homepage = "https://github.com/gruntwork-io/terragrunt-ls";
    license = licenses.mit;
    maintainers = [ ];
    platforms = platforms.unix;
  };
}
