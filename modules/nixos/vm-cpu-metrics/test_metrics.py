from pathlib import Path
from tempfile import TemporaryDirectory

from metrics import collect


def write(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(value + "\n")
    return path


def test_placement(root):
    groups = root / "sys/fs/cgroup"
    write(groups / "cpuset.cpus.effective", "0-3,14-19,30-31")
    vms = groups / "system.slice/system-microvm.slice"
    vm = vms / "microvm@k3s-worker-1.service"
    write(vm / "cgroup.events", "populated 1\nfrozen 0")
    write(vms / "microvm@retired.service/cgroup.events", "populated 0")
    write(vm / "cpuset.cpus.partition", "root")
    write(vm / "cpuset.cpus.effective", "4-5,20-21")
    write(vm / "cpuset.cpus.exclusive.effective", "4,5,20,21")
    config = {"vms": {"k3s-worker-1": [4, 5, 20, 21]}, "sata": None}

    def sample():
        return [s for s in collect(config, root) if s.endswith((" 0", " 1"))]

    good = 'microvm_cpu_partition_ok{vm="k3s-worker-1"} 1'
    bad = good[:-1] + "0"
    assert sample() == [good]
    write(vm / "cpuset.cpus.partition", "root invalid (no cpu)")
    assert sample() == [bad]
    write(vm / "cpuset.cpus.partition", "root")
    write(vm / "cpuset.cpus.exclusive.effective", "")
    assert sample() == [bad]
    write(vm / "cpuset.cpus.exclusive.effective", "4-5,20-21")

    config["sata"] = str(write(root / "dev/sdx", ""))
    assert sample() == [good, "microvm_sata_irq_ok 0"]
    write(root / "sys/devices/system/cpu/cpu15/topology/thread_siblings_list", "15,31")
    controller = root / "sys/devices/pci/controller"
    disk = controller / "ata/host/target/lun"
    disk.mkdir(parents=True)
    block = root / "sys/class/block/sdx"
    block.mkdir(parents=True)
    (block / "device").symlink_to(disk)
    driver = root / "sys/bus/pci/drivers/ahci"
    driver.mkdir(parents=True)
    (controller / "driver").symlink_to(driver)
    for irq in ("67", "72"):
        write(controller / "msi_irqs" / irq, "msi")
        write(root / "proc/irq" / irq / "effective_affinity_list", "15")
    assert sample() == [good, "microvm_sata_irq_ok 1"]
    write(root / "proc/irq/72/effective_affinity_list", "20")
    assert sample() == [good, "microvm_sata_irq_ok 0"]
    write(root / "proc/irq/72/effective_affinity_list", "15")
    write(vm / "cpuset.cpus.effective", "4-5,20-21,31")
    assert sample() == [bad, "microvm_sata_irq_ok 0"]


if __name__ == "__main__":
    with TemporaryDirectory() as scratch:
        test_placement(Path(scratch))
