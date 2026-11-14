{ pkgs, ... }:
let
  raidEvent = pkgs.writeShellScript "r720-md-event" ''
    # 2026-11-13: log mdadm monitor events until alert routing is designed.
    # No mail credentials or live service enrollment in the install draft.
    exec ${pkgs.util-linux}/bin/logger -p daemon.warning -t mdadm -- "$*"
  '';
in
{
  # Disko enables swraid; the PROGRAM keeps mdmonitor usable without an MTA.
  # TODO(operations): wire monitored RAID/SMART alerts before storing real data.
  boot.swraid.mdadmConf = ''
    PROGRAM ${raidEvent}
  '';
  services.smartd.enable = true;
  services.fstrim = {
    enable = true;
    interval = "weekly";
  };
  # Reset the upstream util-linux unit's all-filesystems ExecStart: SSD only,
  # no TRIM/discard on the SAS HDD array.
  systemd.services.fstrim.serviceConfig.ExecStart = [
    ""
    "${pkgs.util-linux}/bin/fstrim --verbose /"
  ];

  # Empty root-owned destinations only. Future consumers must depend on the
  # mount (RequiresMountsFor=/srv/bulk) so an absent array cannot fill the SSD.
  # Garage DATA may use garage-cold; Garage LMDB/metadata, Mayastor, hot data
  # and etcd WALs MUST stay on a separately verified SSD tier. No services or
  # guest passthrough are enabled by these directories.
  systemd.tmpfiles.rules = [
    "d /srv/bulk/garage-cold 0700 root root - -"
    "d /srv/bulk/restic 0700 root root - -"
    "d /srv/bulk/thanos 0700 root root - -"
  ];
  systemd.services.systemd-tmpfiles-setup.unitConfig.RequiresMountsFor = [ "/srv/bulk" ];

  # Bounded weekly parity verification; no automatic repair/--assume-clean.
  systemd.services.r720-raid-check = {
    description = "Check R720 bulk RAID6 parity";
    unitConfig.RequiresMountsFor = [ "/srv/bulk" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = pkgs.writeShellScript "r720-raid-check" ''
        set -eu
        raid=$(basename "$(readlink -f /dev/md/bulk)")
        md=/sys/class/block/"$raid"/md
        [ "$(cat "$md/sync_action")" = idle ] || exit 0
        echo 50000 > "$md/sync_speed_max"
        echo check > "$md/sync_action"
      '';
    };
  };
  systemd.timers.r720-raid-check = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "Sun *-*-* 04:00:00";
      Persistent = true;
      RandomizedDelaySec = "30min";
    };
  };
}
