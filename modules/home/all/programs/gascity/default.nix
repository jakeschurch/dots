{ lib, pkgs, ... }:
{
  # New gascity cities embed this prompt. Gastown can opt in via [[patches.agent]].
  xdg.configFile."gascity/mayor.template.md".source = ./mayor.template.md;
  xdg.configFile."gascity/mayor-handbacks.toml".source = ./mayor-handbacks.toml;
  xdg.configFile."gascity/foundry.toml".source = ./foundry.toml;
  xdg.configFile."gascity/witness.template.md".source = ./witness.template.md;
  xdg.configFile."gascity/deacon.template.md".source = ./deacon.template.md;
  # Foundry includes foundry-events.toml after foundry.toml. The exact
  # session names depend on the rigs installed on this machine.
  home.activation.foundryEvents = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    run ${lib.getExe pkgs.python3} -I ${./foundry-events.py} \
      "$HOME/Projects/nix-foundry/city.toml" \
      "$HOME/.config/gascity/witness.template.md" \
      "$HOME/.config/gascity/foundry-events.toml"
  '';
  # Link this file into formulas/ in cities using the Forgejo workflow.
  xdg.configFile."gascity/mol-forgejo.toml".source = ./mol-forgejo.toml;
}
