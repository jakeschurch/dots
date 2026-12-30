{
  # Set prompt_template in the city's [[patches.agent]] for gastown.mayor
  # to the absolute path of this file under the user's XDG config directory.
  xdg.configFile."gascity/mayor.template.md".source = ./mayor.template.md;
  # Link this file into formulas/ in cities using the Forgejo workflow.
  xdg.configFile."gascity/mol-forgejo.toml".source = ./mol-forgejo.toml;
}
