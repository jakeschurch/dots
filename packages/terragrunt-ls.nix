{
  pkgs ? import <nixpkgs> { },
}:

pkgs.buildGoModule rec {
  pname = "terragrunt-ls";
  version = "0.0.6-unstable-2026-12-03";

  src = pkgs.fetchFromGitHub {
    owner = "gruntwork-io";
    repo = "terragrunt-ls";
    rev = "37ba6a87518ab6f3abcb412c78098a581f494271";
    sha256 = "sha256-DoslTNYVxFyJT4Lszjl7tQXL+86q3Zhwb4h4q/iFAfs=";
  };

  vendorHash = "sha256-J5RNSi9uLyqeWXJUL+8d71GwTv1W8VOjbaa+sopwVvw=";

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
