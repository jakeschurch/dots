# Each member has its own LV, even on a worker hosting multiple voters.
{
  vg,
  worker,
  voter,
  claim,
  memberId,
  uuid,
  legacyParent ? false,
}:
{
  lib,
  pkgs,
  utils,
  ...
}:
let
  # A thick LV keeps its name and filesystem identity across a later pvmove.
  lv = if legacyParent then "openebs-w6" else "openebs-oe${toString voter}";
  device = "/dev/${vg}/${lv}";
  deviceUnit = "${utils.escapeSystemdPath device}.device";
  serial = "oe${toString voter}-w${toString worker}";
  # Retain W6's original parent mount. Other workers have neighboring claims.
  mount = "/var/lib/rancher/openebs/etcd" + lib.optionalString (!legacyParent) "/${claim}";
  vm = "k3s-worker-${toString worker}";
  hostGuard = pkgs.writeShellApplication {
    name = "check-${lv}-lv";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.lvm2
      pkgs.util-linux
    ];
    text = ''
      dev=${device}
      test -b "$dev"
      grep -q '^LVM-' "/sys/class/block/$(basename "$(readlink -e "$dev")")/dm/uuid"
      # A mounted recovery filesystem or a second opener must block VM start.
      [[ "$(dmsetup info -c --noheadings -o open "$dev")" =~ ^[[:space:]]*0[[:space:]]*$ ]]
      test "$(blockdev --getsize64 "$dev")" = 17179869184
      test "$(blkid -p -s TYPE -o value "$dev")" = xfs
      test "$(blkid -p -s UUID -o value "$dev")" = ${uuid}
    '';
  };
in
{
  disko.devices.lvm_vg.${vg}.lvs.${lv}.size = "16G";
  systemd.services."microvm@${vm}" = {
    requires = [ deviceUnit ];
    after = [ deviceUnit ];
    serviceConfig.ExecStartPre = [ "+${lib.getExe hostGuard}" ];
  };

  services.k3s-cluster.vms.${vm} = {
    performance.devices.${serial} = 2;
    extraModules = [
      (
        { pkgs, utils, ... }:
        let
          disk = "/dev/disk/by-id/virtio-${serial}";
          guard = pkgs.writeShellApplication {
            name = "check-${lv}-member";
            runtimeInputs = [
              pkgs.coreutils
              pkgs.util-linux
            ];
            # An empty local PV can trigger Bitnami's member replacement logic.
            text = ''
              root=${mount}
              member="$root${lib.optionalString legacyParent "/${claim}"}/data/member"
              test -b ${disk}
              test "$(findmnt -rn -M "$root" -o MAJ:MIN)" = "$(lsblk -drn -o MAJ:MIN ${disk})"
              test "$(blkid -p -s UUID -o value ${disk})" = ${uuid}
              test "$(realpath -e "$member")" = "$member"
              # Written only after an offline, checksum-verified copy and sync.
              test "$(cat "$root/.migrated")" = "${claim} ${memberId}"
              fs="$(stat -c %d "$root")"
              for file in "$member/snap/db" "$member"/wal/*.wal; do
                test -f "$file"
                test -s "$file"
                test "$(realpath -e "$file")" = "$file"
                test "$(stat -c '%d:%u' "$file")" = "$fs:1001"
              done
            '';
          };
        in
        {
          microvm.cloud-hypervisor.extraArgs = lib.mkOrder (1500 + voter) [
            "--disk"
            "path=${device},direct=on,readonly=off,image_type=raw,sparse=off,num_queues=2,serial=${serial},id=${serial}"
          ];
          fileSystems.${mount} = {
            device = disk;
            fsType = "xfs";
            options = [
              "noatime"
              "nodiscard"
              "nofail"
            ];
          };
          systemd.services.k3s = {
            bindsTo = [ "${utils.escapeSystemdPath mount}.mount" ];
            after = [ "${utils.escapeSystemdPath mount}.mount" ];
            serviceConfig.ExecStartPre = lib.mkBefore [ "+${lib.getExe guard}" ];
          };
        }
      )
    ];
  };
}
