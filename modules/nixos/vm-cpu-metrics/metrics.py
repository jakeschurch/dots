"""Read effective Linux CPU placement and emit node_exporter textfile metrics."""

import json
import sys
import time
from pathlib import Path


def cpus(path):
    result = set()
    mask = path.read_text().strip()
    for part in mask.split(",") if mask else []:
        first, _, last = part.partition("-")
        result.update(range(int(first), int(last or first) + 1))
    return result


def sata_ok(root, device, guests, host):
    siblings = cpus(root / "sys/devices/system/cpu/cpu15/topology/thread_siblings_list")
    if siblings != {15, 31} or not siblings <= host or siblings & guests:
        return False
    disk = Path(device).resolve(strict=True)
    controller = (root / "sys/class/block" / disk.name / "device/../../../..").resolve(
        strict=True
    )
    if (controller / "driver").resolve(
        strict=True
    ) != root / "sys/bus/pci/drivers/ahci":
        return False
    vectors = list((controller / "msi_irqs").iterdir())
    return bool(vectors) and all(
        cpus(root / "proc/irq" / irq.name / "effective_affinity_list") == {15}
        for irq in vectors
    )


def collect(expected, root=Path("/")):
    groups = root / "sys/fs/cgroup"
    host = cpus(groups / "cpuset.cpus.effective")
    guests = set()
    yield "# HELP microvm_cpu_partition_ok Populated VM has its expected exclusive CPU partition."
    yield "# TYPE microvm_cpu_partition_ok gauge"
    for group in (groups / "system.slice/system-microvm.slice").iterdir():
        if not group.match("microvm@*.service"):
            continue
        if "populated 1" not in (group / "cgroup.events").read_text().splitlines():
            continue
        vm = group.name.removeprefix("microvm@").removesuffix(".service")
        actual = cpus(group / "cpuset.cpus.effective")
        guests.update(actual)
        ok = (
            bool(actual)
            and (group / "cpuset.cpus.partition").read_text().strip() == "root"
            and actual == set(expected["vms"].get(vm, []))
            and actual == cpus(group / "cpuset.cpus.exclusive.effective")
            and not actual & host
        )
        yield f"microvm_cpu_partition_ok{{vm={json.dumps(vm)}}} {int(ok)}"
    if expected["sata"]:
        try:
            ok = sata_ok(root, expected["sata"], guests, host)
        except (OSError, ValueError):
            ok = False
        yield "# HELP microvm_sata_irq_ok S4510 interrupts target CPU 15 with both siblings reserved for the host."
        yield "# TYPE microvm_sata_irq_ok gauge"
        yield f"microvm_sata_irq_ok {int(ok)}"
    yield "# HELP microvm_host_check_timestamp_seconds Unix time of the last completed host check."
    yield "# TYPE microvm_host_check_timestamp_seconds gauge"
    yield f"microvm_host_check_timestamp_seconds {int(time.time())}"


if __name__ == "__main__":
    print(*collect(json.loads(Path(sys.argv[1]).read_text())), sep="\n")
