{
  writeShellApplication,
  writeText,
  claude,
  codex,
  coreutils,
  diffutils,
  git,
  gnugrep,
  jq,
}:
let
  # Add-only. Each CLI maintains its own install state and hook approvals.
  plugins = {
    "caveman@caveman" = {
      repo = "JuliusBrussee/caveman";
      agents = [
        "claude"
        "codex"
      ];
    };
    "unslop@heydamir" = {
      repo = "heydamir/unslop";
      agents = [
        "claude"
        "codex"
      ];
    };
    "ponytail@ponytail" = {
      repo = "DietrichGebert/ponytail";
      agents = [
        "claude"
        "codex"
      ];
    };
  };
in
writeShellApplication {
  name = "activate-agent-plugins";
  runtimeInputs = [
    claude
    codex
    coreutils
    diffutils
    git
    gnugrep
    jq
  ];
  runtimeEnv.AGENT_PLUGINS = writeText "agent-plugins.json" (builtins.toJSON plugins);
  text = builtins.readFile ./activate.sh;
}
