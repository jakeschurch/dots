_:
# shortcut: remove when nixpkgs fixes the Flit <4 requirement in hid-parser.
_: prev: {
  pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
    (pyFinal: pyPrev: {
      hid-parser = pyPrev.hid-parser.override { flit-core = pyFinal.flit-core_3; };
    })
  ];
}
