{
  stdenv,
  kernel,
  kernelModuleMakeFlags,
}:
stdenv.mkDerivation {
  pname = "artemis-nvme";
  inherit (kernel) version src;
  nativeBuildInputs = kernel.moduleBuildDependencies;
  unpackPhase = ''
    runHook preUnpack
    tar -xf "$src" --strip-components=4 --wildcards 'linux-*/drivers/nvme/host/*'
    runHook postUnpack
  '';
  patches = [ ./nvme-host-irqs.patch ];

  # Build just the PCI driver against the same kernel as nvme-core.
  makeFlags = kernelModuleMakeFlags ++ [
    "-C"
    "${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
    "M=$(PWD)"
    "INSTALL_MOD_PATH=$(out)"
    "INSTALL_MOD_DIR=updates"
  ];
  postPatch = ''
    printf '%s\n' 'obj-m := nvme.o' 'nvme-y := pci.o' 'ccflags-y += -I$(src)' > Makefile
  '';
  buildFlags = [ "modules" ];
  installTargets = [ "modules_install" ];
}
