{
  config,
  flake,
  lib,
  pkgs,
  ...
}:
let
  inherit (flake) inputs;

  llmAgents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
  agentDesktop = llmAgents.agent-desktop;
  desktopPlatform = if pkgs.stdenv.hostPlatform.isDarwin then "macos" else "linux";

  humanizer = pkgs.fetchFromGitHub {
    owner = "blader";
    repo = "humanizer";
    rev = "a32f24407364c74c812b43c15926d638bee1e072";
    hash = "sha256-QlDk018RSGwHeLbPGQXSvtFpQTSsD+3pEVdaigTb3zQ=";
  };

  impeccable = pkgs.fetchFromGitHub {
    owner = "pbakaus";
    repo = "impeccable";
    rev = "cd6468b3fa292d0c1625ebf275e0221d14858b77";
    hash = "sha256-iy6tW8aQnPH3kf6N2HbTZXQCH48XHBYx1OlRqG3Pdjk=";
  };

in
{
  # Skills live in ../agent-skills/{shared,claude,codex}/<name>/SKILL.md.
  # shared -> both agents, claude/codex -> that agent only. Linked per skill
  # (not the whole dir) so ~/.claude/skills/synced (claude.ai sync) survives,
  # and out of store so edits apply on next session start without a rebuild.
  home.file =
    let
      skillsSrc = ../agent-skills;
      skillsLive = "${config.home.homeDirectory}/.dots/modules/home/all/services/agent-skills";
      skillsIn =
        bucket:
        builtins.attrNames (
          lib.filterAttrs (_: type: type == "directory") (builtins.readDir (skillsSrc + "/${bucket}"))
        );
      linkBucket =
        target: bucket:
        lib.listToAttrs (
          map (name: {
            name = "${target}/${name}";
            value = {
              source = config.lib.file.mkOutOfStoreSymlink "${skillsLive}/${bucket}/${name}";
              force = true;
            };
          }) (skillsIn bucket)
        );
      linkPackagedSkills =
        target:
        lib.mapAttrs' (name: source: lib.nameValuePair "${target}/${name}" { inherit source; }) {
          agent-desktop = "${agentDesktop}/share/skills/agent-desktop/agent-desktop";
          "agent-desktop-${desktopPlatform}" =
            "${agentDesktop}/share/skills/agent-desktop/agent-desktop-${desktopPlatform}";
          "humanizer/SKILL.md" = "${humanizer}/SKILL.md";
          impeccable = "${impeccable}/${target}/impeccable";
        };
    in
    linkPackagedSkills ".claude/skills"
    // linkPackagedSkills ".agents/skills"
    // linkBucket ".claude/skills" "shared"
    // linkBucket ".claude/skills" "claude"
    // linkBucket ".agents/skills" "shared"
    // linkBucket ".agents/skills" "codex";
}
