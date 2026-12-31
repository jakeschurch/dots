{ pkgs, ... }:
{
  programs.wezterm = {
    enable = true;
    enableZshIntegration = true;

    # CoreText can briefly lose the font while nix-darwin refreshes /Library/Fonts.
    extraConfig =
      builtins.replaceStrings [ "@jetbrainsMono@" ] [ "${pkgs.nerd-fonts.jetbrains-mono}" ]
        (builtins.readFile ./wezterm.lua);
  };
}
