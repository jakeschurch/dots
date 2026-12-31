{
  gascity,
  lib,
  pkgs,
  ...
}:
let
  completionsFor =
    package:
    let
      name = package.meta.mainProgram or package.pname;
      completion =
        shell:
        pkgs.runCommand "${name}-${shell}-completion" { } ''
          ${lib.getExe package} completion ${shell} > "$out"
        '';
    in
    {
      ".config/fish/completions/${name}.fish".source = completion "fish";
      ".cache/zsh/completions/_${name}".source = completion "zsh";
    };
in
{
  home.file = lib.mergeAttrsList (
    map completionsFor [
      pkgs.colima
      gascity
    ]
  );
}
