{
  # New gascity cities embed this prompt. Gastown can opt in via [[patches.agent]].
  xdg.configFile."gascity/mayor.template.md".source = ./mayor.template.md;
  xdg.configFile."gascity/mayor-handbacks.toml".source = ./mayor-handbacks.toml;
  # Link this file into formulas/ in cities using the Forgejo workflow.
  xdg.configFile."gascity/mol-forgejo.toml".source = ./mol-forgejo.toml;
}
