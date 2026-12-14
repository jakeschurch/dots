{
  gruvbox,
  pkgs,
  config,
  ...
}:
{
  home.packages = [
    (pkgs.symlinkJoin {
      name = "k9s";
      paths = [ pkgs.k9s ];
      nativeBuildInputs = [ pkgs.makeWrapper ];
      postBuild = ''
        wrapProgram $out/bin/k9s --set GODEBUG vdso=0
      '';
    })
    pkgs.stern
    pkgs.kubectl-neat
  ];

  home.sessionVariables."K9S_CONFIG_DIR" = "${config.xdg.configHome}/k9s";

  xdg.configFile."k9s/skins/gruvbox.yaml" = {
    force = true;
    source = pkgs.replaceVars ./gruvbox.yaml {
      inherit (gruvbox)
        bright_purple
        dark0_soft
        dark1
        light1
        light3
        neutral_aqua
        neutral_blue
        neutral_green
        neutral_red
        neutral_yellow
        ;
    };
  };

  xdg.configFile."k9s" = {
    recursive = true;
    source = ./config;
    force = true;
  };
}
