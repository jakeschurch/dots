{
  config,
  lib,
  pkgs,
  ...
}:
{
  # 2026-11-12 (margo-0u0.155): monitor SSD wear on both microVM hosts.
  # Empty devices enables discovery; nixpkgs grants SATA/NVMe access via
  # block-sd/block-blkext/char-nvme and CAP_SYS_RAWIO/CAP_SYS_ADMIN.
  services.prometheus.exporters.smartctl = {
    enable = true;
    listenAddress = "0.0.0.0";
    port = 9633;
    # Prometheus scrapes cached JSON every minute; query disks only every 5m.
    maxInterval = "5m";
  };

  systemd.services.prometheus-smartctl-exporter =
    lib.mkIf config.services.prometheus.exporters.smartctl.enable
      {
        # 2026-11-12: udev add does not fire on switch. Refresh existing NVMe ACLs
        # on every exporter start, including deploy-rs activation, without reboot.
        # '+' bypasses user/capability/sandbox restrictions for this command only;
        # the exporter keeps nixpkgs hardening and DeviceAllow = char-nvme rw.
        # Keep nixpkgs' udev rule to grant the same ACL on hotplug and reboot.
        serviceConfig.ExecStartPre = [
          "+${pkgs.writeShellScript "smartctl-nvme-access" ''
            for device in /dev/nvme[0-9]*; do
              [ -c "$device" ] || continue
              if ! ${pkgs.acl}/bin/setfacl -m g:smartctl-exporter-access:rw "$device"; then
                echo "smartctl: could not refresh NVMe ACL on $device (device may have vanished)" >&2
              fi
            done
          ''}"
        ];
      };
}
