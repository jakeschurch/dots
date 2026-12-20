{ config, lib, ... }:
let
  inherit (config.services.k3s-cluster) vms;
  cpus = lib.concatMap (vm: vm.cpuSet) (lib.attrValues vms);
  slice = "system-microvm.slice";
in
{
  imports = [ ../vm-cpu-metrics ];

  assertions = [
    {
      assertion = lib.length cpus == lib.length (lib.unique cpus);
      message = "Each K3s VM needs a disjoint CPU partition.";
    }
  ];

  systemd.slices.system-microvm.sliceConfig.AllowedCPUs = lib.concatMapStringsSep "," toString cpus;

  systemd.services = {
    # Nested partition roots need exclusive CPUs delegated through both ancestors.
    vm-cpu-partitions = {
      requires = [ slice ];
      after = [ slice ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script = ''
        cd /sys/fs/cgroup/system.slice
        cpus=$(cat ${slice}/cpuset.cpus)
        test -n "$cpus"
        for group in . ${slice}; do
          echo "$cpus" > "$group/cpuset.cpus.exclusive"
          test "$(cat "$group/cpuset.cpus.exclusive.effective")" = "$cpus"
        done
      '';
    };
  }
  // lib.mapAttrs' (
    name: _:
    lib.nameValuePair "microvm@${name}" {
      wants = [ "vm-cpu-partitions.service" ];
      after = [ "vm-cpu-partitions.service" ];
      # Retain load balancing within each VM's AllowedCPUs from vmetal.
      serviceConfig.CPUSetPartition = "root";
    }
  ) vms;
}
