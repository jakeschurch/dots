{ inputs, ... }:
let
  pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
  checkHost =
    host:
    let
      cfg = inputs.self.nixosConfigurations.${host}.config;
    in
    assert cfg.services.prometheus.exporters.node.enable;
    assert builtins.elem "--collector.textfile.directory=/run/microvm-host-check"
      cfg.services.prometheus.exporters.node.extraFlags;
    assert cfg.systemd.timers.microvm-host-check.wantedBy == [ "timers.target" ];
    true;
in
{
  flake.checks.x86_64-linux.vm-cpu-metrics =
    assert builtins.all checkHost [
      "apollo"
      "artemis"
    ];
    pkgs.runCommand "vm-cpu-metrics" { } ''
      ${pkgs.python3}/bin/python3 ${../nixos/vm-cpu-metrics}/test_metrics.py
      touch "$out"
    '';
}
