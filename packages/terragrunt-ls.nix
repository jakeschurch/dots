{
  pkgs ? import <nixpkgs> { },
}:

pkgs.buildGoModule rec {
  pname = "terragrunt-ls";
  version = "0.0.6-unstable-2026-12-01";

  src = pkgs.fetchFromGitHub {
    owner = "gruntwork-io";
    repo = "terragrunt-ls";
    rev = "e2c8ae048f502f464fef74743b072958969dede4";
    sha256 = "sha256-sdFvr1o1xbvUiwB8Ly0V3fFrzp1TAH+KVHBbFiZafY4=";
  };

  vendorHash = "sha256-iM64mgs+LhbUTUDIckUgXdjKP4UZmdpXLge7LrCEI8Y=";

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
