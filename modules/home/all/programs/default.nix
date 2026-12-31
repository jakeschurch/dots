{
  ...
}:
{
  _module.args.gruvbox = import ../../../data/gruvbox.nix;

  imports = [
    ./browser.nix
    ./completions.nix
    ./dictation.nix
    ./fd.nix
    ./fish
    ./gascity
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
    ./zsh
  ];
}
