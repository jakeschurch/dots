{ inputs, ... }:
let
  pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
  host = inputs.self.nixosConfigurations.artemis.config;
in
{
  flake.checks.x86_64-linux.artemis-nvme =
    assert pkgs.lib.versions.majorMinor host.boot.kernelPackages.kernel.version == "7.3";
    assert builtins.elem "nvme.host_irq_ids=0x144da808,0x144da80a" host.boot.kernelParams;
    assert builtins.elem "nvme.host_irq_cpus=0,1,2,3,64,65,66,67" host.boot.kernelParams;
    pkgs.testers.runNixOSTest {
      name = "artemis-nvme";
      nodes.machine = {
        boot = {
          inherit (host.boot) kernelPackages extraModulePackages;
          initrd.kernelModules = [ "nvme" ];
          kernelParams = [
            "nvme.host_irq_ids=0x1b360010"
            "nvme.host_irq_cpus=0,1"
          ];
        };
        virtualisation = {
          cores = 4;
          qemu.options = [
            "-drive if=none,id=a,format=raw,file=./a.img"
            "-drive if=none,id=b,format=raw,file=./b.img"
            "-device nvme,drive=a,serial=target,max_ioqpairs=4"
            "-device nvme,drive=b,serial=control,max_ioqpairs=4,use-intel-id=on"
          ];
        };
      };
      testScript = ''
        import re
        import subprocess

        for img in ("a", "b"):
            subprocess.run(["truncate", "-s", "32M", f"vm-state-machine/{img}.img"], check=True)
        machine.start()
        machine.wait_for_unit("multi-user.target")
        machine.succeed("udevadm settle")
        seen = set()
        for ctrl in ("nvme0", "nvme1"):
            path = f"/sys/class/nvme/{ctrl}"
            serial = machine.succeed(f"cat {path}/serial").strip()
            assert serial in ("target", "control")
            seen.add(serial)
            assert machine.succeed(f"cat {path}/queue_count").strip() == "5"

            def interrupts():
                rows = machine.succeed("cat /proc/interrupts").splitlines()
                return {
                    int(row.split()[-1].split("q")[-1]): (row.split()[0][:-1], list(map(int, row.split()[1:5])))
                    for row in rows if re.search(rf"\b{ctrl}q\d+$", row)
                }

            before = interrupts()
            assert set(before) == set(range(5)), before
            for cpu in range(4):
                machine.succeed(f"taskset -c {cpu} dd if=/dev/zero of=/dev/{ctrl}n1 bs=4096 seek={cpu} count=1 oflag=direct conv=fsync")
            after = interrupts()
            for queue, (irq, counts) in after.items():
                cpu = machine.succeed(f"cat /proc/irq/{irq}/effective_affinity_list").strip()
                if serial == "target":
                    assert cpu == str(queue % 2), (ctrl, queue, cpu)
                if queue:
                    submit = machine.succeed(f"cat /sys/block/{ctrl}n1/mq/{queue-1}/cpu_list").strip()
                    if serial == "control":
                        assert cpu == submit, (queue, cpu, submit)
                    active = {i for i in range(4) if counts[i] > before[queue][1][i]}
                    assert active == {int(cpu)}, (ctrl, queue, cpu, active)
            assert set(after) == set(before)
        assert seen == {"target", "control"}
      '';
    };
}
