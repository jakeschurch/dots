{
  # New gascity cities embed this prompt. Gastown can opt in via [[patches.agent]].
  xdg.configFile."gascity/mayor.template.md".source = ./mayor.template.md;
  # Link this file into formulas/ in cities using the Forgejo workflow.
  xdg.configFile."gascity/mol-forgejo.toml".source = ./mol-forgejo.toml;
}
