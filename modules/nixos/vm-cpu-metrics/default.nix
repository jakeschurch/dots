{
  config,
  lib,
  pkgs,
  ...
}:
let
  directory = "microvm-host-check";
  expected = pkgs.writeText "microvm-host-check.json" (
    builtins.toJSON {
      vms = lib.mapAttrs (_: vm: vm.cpuSet) config.services.k3s-cluster.vms;
      sata = config.disko.devices.disk.s4510.device or null;
    }
  );
in
{
  config = lib.mkIf (config.services.k3s-cluster.enable or false) {
    services.prometheus.exporters.node.extraFlags = [
      "--collector.textfile.directory=/run/${directory}"
    ];

    systemd.timers.microvm-host-check = {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "30s";
        OnUnitActiveSec = "1min";
        AccuracySec = "5s";
      };
    };

    # Observe running guests without pulling any VM or disk into the transaction.
    systemd.services.microvm-host-check = {
      serviceConfig = {
        Type = "oneshot";
        User = config.services.prometheus.exporters.node.user;
        RuntimeDirectory = directory;
        RuntimeDirectoryPreserve = "yes";
        ProtectSystem = "strict";
        ProtectHome = true;
        NoNewPrivileges = true;
        DevicePolicy = "closed";
      };
      script = ''
        cd "$RUNTIME_DIRECTORY"
        ${pkgs.python3}/bin/python3 ${./metrics.py} ${expected} > check.tmp
        mv -f check.tmp check.prom
      '';
    };
  };
}
