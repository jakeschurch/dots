_:
# shortcut: remove each override when nixpkgs supports building it with Flit 4.
_: prev: {
  pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
    (
      pyFinal: pyPrev:
      prev.lib.genAttrs [
        "hid-parser"
        "mdformat-footnote"
        "mdformat-frontmatter"
        "mdformat-gfm-alerts"
        "mdformat-simple-breaks"
      ] (name: pyPrev.${name}.override { flit-core = pyFinal.flit-core_3; })
    )
  ];
}
