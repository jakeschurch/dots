{ pkgs, ... }:
{
  ".." = "cd ../";
  k9s = "k9s --headless";
  sed = "${pkgs.gnused}/bin/sed";
  gsed = "${pkgs.gnused}/bin/sed";

  catimg = "wezterm imgcat";
  imgcat = "wezterm imgcat";

  ssh = "ssh-wrapper";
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
}
