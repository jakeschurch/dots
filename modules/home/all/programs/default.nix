{
  ...
}:
{
  _module.args.gruvbox = import ../../../data/gruvbox.nix;

  imports = [
    ./browser.nix
    ./dictation.nix
    ./fd.nix
    ./fish
    ./git
    ./hyprland
    ./k9s
    ./neovim
    ./psql.nix
    ./ripgrep.nix
    ./scripts
    ./slack.nix
    ./ssh.nix
    ./tablet-calibration.nix
    ./terragrunt.nix
    ./tmux.nix
    ./wezterm
    ./rex.nix
    ./zsh
  ];
}
