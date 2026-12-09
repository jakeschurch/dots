{
  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.zst";
    nur.url = "github:nix-community/NUR";
    nur.inputs.nixpkgs.follows = "nixpkgs";

    neovim-nightly-overlay.url = "github:nix-community/neovim-nightly-overlay";
    neovim-nightly-overlay.inputs.nixpkgs.follows = "nixpkgs";

    wayland-vpets.url = "github:furudbat/wayland-vpets";
    wayland-vpets.inputs.nixpkgs.follows = "nixpkgs";

    nix-index-database.url = "github:Mic92/nix-index-database";
    nix-index-database.inputs.nixpkgs.follows = "nixpkgs";

    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    blink-pairs.url = "github:saghen/blink.pairs";
    blink-pairs.inputs.nixpkgs.follows = "nixpkgs";

    nixGL = {
      url = "github:guibou/nixGL";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    llm-agents.url = "github:numtide/llm-agents.nix";
    llm-agents.inputs.nixpkgs.url = "https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.zst";

    bun2nix = {
      url = "github:nix-community/bun2nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko/latest";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    treefmt-nix.url = "github:numtide/treefmt-nix";
    treefmt-nix.inputs.nixpkgs.follows = "nixpkgs";

    git-hooks-nix.url = "github:cachix/git-hooks.nix";
    git-hooks-nix.inputs.nixpkgs.follows = "nixpkgs";

    nix-darwin.url = "github:LnL7/nix-darwin";
    nix-darwin.inputs.nixpkgs.follows = "nixpkgs";

    mcp-hub.url = "github:ravitemer/mcp-hub";
    mcp-hub.inputs.nixpkgs.follows = "nixpkgs";
    nixos-unified.url = "github:srid/nixos-unified";
    flake-parts.url = "github:hercules-ci/flake-parts";

    rose-pine-hyprcursor = {
      url = "github:ndom91/rose-pine-hyprcursor";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    xremap-flake = {
      url = "github:xremap/nix-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    noctalia = {
      url = "github:noctalia-dev/noctalia/v5.4.1";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # jakeschurch/agents noctalia plugin (Claude Code + Codex sessions in the bar)
    noctalia-agents = {
      url = "github:jakeschurch/noctalia-agents";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # jakeschurch/voxtype noctalia plugin (dictation indicator + waveform in the bar)
    noctalia-voxtype = {
      url = "github:jakeschurch/noctalia-voxtype";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    expert.url = "github:elixir-lang/expert";
    expert.inputs.nixpkgs.url = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.zst";

    argonaut = {
      url = "github:darksworm/argonaut";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # k3s ONLY. Pinned separately from the flake-wide nixpkgs because
    # Kubernetes forbids skipping a control-plane minor, so the cluster's k3s
    # has to advance on its own schedule: tying it to `nixpkgs` would mean
    # either dragging the whole system closure along to pick up a newer k3s,
    # or being stuck whenever the pinned nixpkgs has not caught up. Consumed
    # via services.k3s-cluster.k3sPackage; see configurations/nixos/*/cluster.nix.
    nixpkgs-k3s.url = "https://releases.nixos.org/nixpkgs/nixpkgs-26.11pre1076565.79b35bf0bda5/nixexprs.tar.zst?rev=79b35bf0bda5cd110f856aa5b5b2c5ba4460dbf5&lastModified=1789844176";

    vmetal.url = "git+https://git.jakeschurch.com/jake/homelab?ref=v1&dir=vmetal";
    vmetal.inputs.nixpkgs.follows = "nixpkgs";
    vmetal.inputs.sops-nix.follows = "sops-nix";

    deploy-rs = {
      url = "github:serokell/deploy-rs";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs:
    inputs.nixos-unified.lib.mkFlake {
      inherit inputs;
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      root = ./.;
    };

  nixConfig = {
    download-attempts = 3;
    http-connections = 25;
    download-buffer-size = 904857600; # 900 MiB
    fallback = true;

    # Sandbox policy is host-specific; use the system/home Nix settings.
    cores = 0;
    max-jobs = "auto";
    max-substitution-jobs = 16;

    builders = [ ];

    extra-substituters = [
      "https://nix-community.cachix.org"
      "https://cache.nixos.org"
    ];

    extra-trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
    ];

    experimental-features = [
      "nix-command"
      "flakes"
      "pipe-operators"
      "auto-allocate-uids"
    ];

    allowed-impure-host-deps = [
      "/usr/bin/ditto" # for darwin builds
      "/bin/sh"
      "/usr/lib/libSystem.B.dylib"
      "/usr/lib/system/libunc.dylib"
      "/dev/zero"
      "/dev/random"
      "/dev/urandom"
    ];
  };
}
