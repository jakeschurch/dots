{ pkgs, ... }:
{
  ".." = "cd ../";
  k9s = "k9s --headless";
  sed = "${pkgs.gnused}/bin/sed";
  gsed = "${pkgs.gnused}/bin/sed";

  catimg = "wezterm imgcat";
  imgcat = "wezterm imgcat";

  codex-alt = "CODEX_HOME=$HOME/.codex-alt codex -c cli_auth_credentials_store=file";

  nix-setup = "~/.dots/./setup.sh";
  # docker = "colima";
  ssh = "ssh-wrapper";
  ap = "ansible-playbook";
  pre-commit = "${pkgs.prek}/bin/prek";
  cat = "bat";
  dc = "docker compose";
  du = "dust";
  fg = " fg";
  k = "kubectl";
  ls = "lsd -lhSt --icon never --color auto --date relative";
  vi = "nvim";
  nvim = "nvim-wrapper";
  n = "nvim-wrapper";

  restart = "reboot";
  tf = "terraform";
  now = ''date -u +"%H:%M:%S"'';

  grep = "${pkgs.gnugrep}/bin/grep";
  egrep = "${pkgs.gnugrep}/bin/egrep";
  fgrep = "${pkgs.gnugrep}/bin/fgrep";

  nix-gc = "nix-collect-garbage";

  groot = "cd $(git top)";
  ka = "kubectl apply -f";
  kd = "kubectl delete -f";
  kud = "kustomize build . --enable-helm | kubectl delete -f";
  kua = "kustomize build . --enable-helm | kubectl apply -f";
}
