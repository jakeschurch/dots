{
  perSystem =
    { pkgs, ... }:
    let
      inherit (pkgs) lib;

      # Custom packages live one-per-file under packages/; the overlay exposes
      # each as pkgs.<basename>. Auto-discover them so no target list is kept by
      # hand here.
      names = map (lib.removeSuffix ".nix") (
        builtins.attrNames (
          lib.filterAttrs (n: t: t == "regular" && lib.hasSuffix ".nix" n) (builtins.readDir ../../packages)
        )
      );

      # Packages opt in with an updateScript for their supported platforms.
      updatable = builtins.filter (
        n:
        (pkgs.${n} or null) != null
        && pkgs.${n} ? updateScript
        && lib.meta.availableOn pkgs.stdenv.hostPlatform pkgs.${n}
      ) names;

      # nix-update's prefetched flake needs a second getFlake copy for reevaluation.
      nixUpdate = pkgs.nix-update.overrideAttrs (old: {
        postPatch = (old.postPatch or "") + ''
          substituteInPlace nix_update/options.py \
            --replace-fail 'return get_flake_store_path(self.import_path)' \
            'path = get_flake_store_path(self.import_path)
                  return f"path:{path}" if path is not None else None'
        '';
      });

      invocation =
        n:
        let
          script = pkgs.${n}.updateScript;
          command = lib.toList (script.command or script);
        in
        lib.escapeShellArgs (
          if builtins.baseNameOf (builtins.head command) == "nix-update" then
            [
              "nix-update"
              "--flake"
              "--build"
              n
            ]
            ++ builtins.tail command
          else
            command
        );

      usesNixUpdate =
        n:
        let
          script = pkgs.${n}.updateScript;
          command = lib.toList (script.command or script);
        in
        builtins.baseNameOf (builtins.head command) == "nix-update";
    in
    {
      # `nix run .#update-packages` — bump every custom package under packages/
      # using its updateScript, including vendorHash for Go modules. The targets
      # and their args are derived from the package set at eval time, so adding a
      # package under packages/ with a passthru.updateScript is all it takes.
      # Run from the flake root; review the resulting diff before committing.
      packages.update-packages = pkgs.writeShellApplication {
        name = "update-packages";
        runtimeInputs = with pkgs; [
          nixUpdate
          nix
          git
          jq
        ];
        text = ''
          export NIX_CONFIG="eval-cache = false"

          warm() {
            local path
            path=$(nix flake metadata --json | jq -r .path)
            nix eval --impure --expr "builtins.getFlake \"$path\"" --apply 'f: f.narHash' > /dev/null
          }

          fail=0
          ${lib.concatMapStringsSep "\n" (n: ''
            warm
            echo ">>> ${invocation n}"
            if ! ${invocation n}; then
              ${lib.optionalString (usesNixUpdate n) ''
                echo ">>> retrying ${n} with dependency hashes refreshed"
                nix-update --flake --build --no-src --version=skip ${lib.escapeShellArg n} || {
                  echo "!!! failed to update ${n}" >&2
                  fail=1
                }
              ''}
              ${lib.optionalString (!(usesNixUpdate n)) ''
                echo "!!! failed to update ${n}" >&2
                fail=1
              ''}
            fi
          '') updatable}
          exit "$fail"
        '';
      };
    };
}
