{
  lib,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  sqlite,
  nix-update-script,
}:
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "agentmaster";
  version = "0.19.0";

  src = fetchFromGitHub {
    owner = "Supersynergy";
    repo = "agentmaster";
    tag = "v${finalAttrs.version}";
    hash = "sha256-u1s6NnEYestfJAUVGbwFz6FbBAPf/nWEMWcjb5HhTcc=";
  };
  cargoHash = "sha256-8vgI/i3Ff6TnmGpUtV0T7XyPV8WAl6nxJDkudyEzGb8=";

  nativeBuildInputs = [ pkg-config ];
  buildInputs = [ sqlite ];

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Monitor and steer coding agents across cmux and tmux sessions";
    homepage = "https://github.com/Supersynergy/agentmaster";
    license = lib.licenses.mit;
    mainProgram = "agentmaster";
    platforms = lib.platforms.linux ++ lib.platforms.darwin;
  };
})
