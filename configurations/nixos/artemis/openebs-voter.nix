{
  lib,
  pkgs,
  utils,
  ...
}:
let
  # A thick LV keeps its name and filesystem identity across a later pvmove.
  device = "/dev/artemisvg/openebs-w6";
  deviceUnit = "${utils.escapeSystemdPath device}.device";
  uuid = "2ea5dead-34ee-4c34-84b5-80546fa55dc3";
  serial = "oe4-w6";
  mount = "/var/lib/rancher/openebs/etcd";
  claim = "pvc-87ba3a76-f656-4fcd-a930-036375a2e50e";
  hostGuard = pkgs.writeShellApplication {
    name = "check-openebs-w6-lv";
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
  disko.devices.lvm_vg.artemisvg.lvs.openebs-w6.size = "16G";
  systemd.services."microvm@k3s-worker-6" = {
    requires = [ deviceUnit ];
    after = [ deviceUnit ];
    serviceConfig.ExecStartPre = [ "+${lib.getExe hostGuard}" ];
  };

  services.k3s-cluster.vms.k3s-worker-6 = {
    performance.devices.${serial} = 2;
    extraModules = [
      (
        { pkgs, utils, ... }:
        let
          disk = "/dev/disk/by-id/virtio-${serial}";
          guard = pkgs.writeShellApplication {
            name = "check-openebs-w6-member";
            runtimeInputs = [
              pkgs.coreutils
              pkgs.util-linux
            ];
            # An empty local PV can trigger Bitnami's member replacement logic.
            text = ''
              root=${mount}
              member="$root/${claim}/data/member"
              test -b ${disk}
              test "$(findmnt -rn -M "$root" -o MAJ:MIN)" = "$(lsblk -drn -o MAJ:MIN ${disk})"
              test "$(blkid -p -s UUID -o value ${disk})" = ${uuid}
              test "$(realpath -e "$member")" = "$member"
              # Written only after an offline, checksum-verified copy and sync.
              test "$(cat "$root/.migrated")" = "${claim} 58a7ab2c28c1a120"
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
          microvm.cloud-hypervisor.extraArgs = lib.mkAfter [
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
