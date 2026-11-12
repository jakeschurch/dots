{ inputs, ... }:
let
  inherit (inputs.nixpkgs) lib;
  checkHost =
    host:
    let
      cfg = inputs.self.nixosConfigurations.${host}.config;
      service = cfg.systemd.services.prometheus-smartctl-exporter;
    in
    assert cfg.services.prometheus.exporters.smartctl.enable;
    assert cfg.services.prometheus.exporters.smartctl.maxInterval == "5m";
    assert lib.any (lib.hasPrefix "+") service.serviceConfig.ExecStartPre;
    assert service.serviceConfig.DynamicUser;
    assert service.serviceConfig.DevicePolicy == "closed";
    assert builtins.elem "char-nvme rw" service.serviceConfig.DeviceAllow;
    assert builtins.elem "smartctl-exporter-access" service.serviceConfig.SupplementaryGroups;
    assert !service.serviceConfig.PrivateDevices;
    assert service.restartIfChanged;
    assert lib.hasInfix "ACTION==\"add\"" cfg.services.udev.extraRules;
    true;
in
{
  # 2026-11-12: catch ACL/unit merging regressions without a VM or deployment.
  flake.checks.x86_64-linux.smartctl-config =
    assert builtins.all checkHost [
      "apollo"
      "artemis"
    ];
    inputs.nixpkgs.legacyPackages.x86_64-linux.runCommand "smartctl-config" { } "touch $out";
}
