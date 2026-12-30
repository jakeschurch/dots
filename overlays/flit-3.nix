_:
# shortcut: remove each override when nixpkgs supports building it with Flit 4.
_: prev: {
  pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
    (
      pyFinal: pyPrev:
      let
        useFlit3 = args: prev.lib.optionalAttrs (args ? flit-core) { flit-core = pyFinal.flit-core_3; };
      in
      prev.lib.genAttrs [
        "hid-parser"
        "mdformat-footnote"
        "mdformat-frontmatter"
        "mdformat-gfm-alerts"
        "mdformat-simple-breaks"
      ] (name: pyPrev.${name}.override useFlit3)
    )
  ];
}
