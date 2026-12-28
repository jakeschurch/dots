{
  pkgs ? import <nixpkgs> { },
}:

pkgs.buildGoModule rec {
  pname = "terragrunt-ls";
  version = "1.0.0-rc1-unstable-2026-12-25";

  src = pkgs.fetchFromGitHub {
    owner = "gruntwork-io";
    repo = "terragrunt-ls";
    rev = "b6047f1516fbe96e23c7c6fe2215203fe8cc8655";
    sha256 = "sha256-FNTxXISneQ70/jybeIF1gZJ5I0NOK1l/K3xedatejbU=";
  };

  vendorHash = "sha256-tn+YAYJIp26RQbzwAkali9TMpD6J6z1PIefOARrN44A=";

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
