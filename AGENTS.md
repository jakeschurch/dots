# Dotfiles

This flake uses nixos-unified and flake-parts to manage Home Manager, NixOS, and macOS configurations.

## Where to edit

- For a program, edit its file or directory under `modules/home/all/programs/`. Register new modules in `programs/default.nix`.
- For shared development tools, edit `modules/home/all/development.nix`.
- For platform-specific home settings, use `modules/home/linux-only.nix` or `modules/home/darwin/`.
- For system settings, use `modules/nixos/` or `modules/darwin/`. Keep host-specific changes under `configurations/`, such as `configurations/nixos/apollo/`.
- For flake inputs, edit `flake.nix`. For build, formatting, and pre-commit rules, see `modules/flake/`.

## Import rules

- `modules/home/all/default.nix` imports every sibling except itself. Keep supporting files inside the module that uses them.
- `overlays/default.nix` calls `callPackage` on every entry in `packages/`. Use `packages/<name>.nix` or `packages/<name>/default.nix`.
- Keep secrets encrypted with SOPS using `.sops.yaml`.

## Validation

| Command | Effect |
| --- | --- |
| `rtk nix develop` | Enter the development shell |
| `rtk nix fmt` | Format the repository |
| `rtk nix flake check` | Run flake checks |
| `rtk nix build` | Build the activation package without applying it |

**`rtk nix run` activates the configuration.** Use it only when activation is intended.
