# R720 installation draft — margo-0u0.160

This is a reviewable host configuration, not authorization to install or join
the cluster. No hardware inventory has been confirmed. Boot the R720 into a
Linux rescue environment now; resolve the inventory and network TODOs before
running the destructive installer later. Keep iDRAC/local console available.

## First boot: collect facts without changing disks

Run as root in the rescue system (install dmidecode, smartmontools, pciutils and
ethtool there if missing):

```sh
dmidecode -t memory
dmidecode -t processor
lsblk -o NAME,SIZE,MODEL,ROTA,SERIAL
ls -l /dev/disk/by-id
smartctl -i /dev/disk/by-id/<each-whole-disk-id>
smartctl -H -A /dev/disk/by-id/<each-whole-disk-id>
ip -br link
ethtool <if>
ethtool -i <if>
lspci -nnk
lscpu
test -d /sys/firmware/efi && echo UEFI
ip -br address
ip route
```

Repeat `smartctl` for the SSD and **every** SAS disk, and `ethtool` for every
physical NIC. Record WWN, serial, size, sector sizes, health and physical bay;
confirm the H310 is in IT mode exposing individual disks. Resolve each chosen
by-id symlink to ensure two aliases do not name the same disk. Confirm the SSD
model/capacity and power-loss protection from the model's vendor documentation;
do not infer PLP from SMART health. Compare a `nixos-generate-config --show-hardware-config`
scan with the draft hardware module, retaining disko's filesystem definitions.

The bead has conflicting RAM/capacity estimates (64–256 GB; ~30–40 TB owned,
not necessarily installed). Count installed bays/disks and usable RAM. Xeon
E5-2637 v1/v2 is a pre-AVX2 machine: retain generic x86_64 packages and the
explicit system-features list. Do not enroll this host as a modern CI builder.

## Replace every placeholder

| File | Placeholder / decision |
| --- | --- |
| `disko-config.nix` | `ata-TODO_R720_BOOT_SSD_SERIAL`: actual SATA boot SSD whole-disk by-id |
| `disko-config.nix` | `wwn-TODO_R720_HDD_01` through `_04`: replace/extend the **entire** HDD list with every intended member; four is a minimum example, not a discovered inventory |
| `configuration.nix` | `r720` hostname; `r720.networkProfile`; all four `TODO-1G-PORT*` and both `TODO-10G-PORT*` names, including the inactive profile for future use |
| `configuration.nix` | `10.10.5.120/24` LAN/cluster-management address and `10.10.5.1` gateway/DNS: obtain an unused reservation and confirm routing |
| `configuration.nix` | `192.168.103.2/24` isolated storage address/subnet: confirm VLAN, switch ports, replication peers and non-overlap; configure any VLAN tagging before selecting 10g |
| `cluster.nix` | Reserved future guest subnet `192.168.102.0/24` / gateway `192.168.102.1`, following apollo `.100` and artemis `.101`; confirm unused |
| `cluster.nix` | Inactive ASN `64521` and router-id: reserve with the later FRR design; do not enable BGP now |
| Hardware modules | Confirm UEFI boot, H310 driver, NIC firmware, CPU/RAM and SSD capacity; no generated UUIDs or AVX2 claims |
| Network modules | MTU 1500 is intentional; change all participating links only after validating the switch and complete path |
| `storage.nix` | RAID/SMART alert destination and operational monitoring remain TODO before placing real data |

The locked root/jake passwords are intentional, not placeholders. Jake inherits
the same authorized public keys, passwordless sudo and sshd port **22222** as
artemis from the shared modules. Confirm possession of a matching private key
before installing. Root SSH is disabled on the installed host. No private keys,
borrowed password hashes or join tokens need copying to a fresh installation.
The host disables shared SOPS credentials and their activation script until
its SSH/age identity has been enrolled in the separately gated design track.

## Select the NIC profile with one option

Set `r720.networkProfile` in `configuration.nix`:

- `"1g-lacp"` (draft default): all four 1GbE ports join `bond0` in 802.3ad
  mode, fast LACP, 100 ms carrier monitoring and layer3+4 hashing. Configure
  the matching switch LAG with all ports in the same VLAN before booting.
  A single flow still has one port's throughput.
- `"1g-active-backup"`: explicit fallback when LACP is unavailable. Use
  independent switch ports in the same VLAN, without a LAG. Link loss selects
  another active member. **LACP negotiation failure does not automatically
  change the Linux bond mode**; select this profile via console/rescue and
  coordinate the switch change. Do not change modes over the only SSH path.
- `"10g"`: one 10GbE port for cluster/management LAN, one for storage/Garage
  replication. The storage link has no default route or DNS, so management
  remains on the cluster port. Any additional 1GbE ports are unconfigured.

The one-gigabit profiles share management/storage traffic over the bond. The
empty `microvm-br` only reserves `192.168.102.1/24`; it has no DHCP, NAT,
forwarding or guests. Networkd preserves foreign routes/nexthops as on the
existing hosts. The integrated FRR skeleton has no peers and bgpd is **off**.
Do not add upstream/host neighbors or modify apollo/artemis in this install.

## Storage and destructive installation

- SATA SSD: 1 GiB FAT ESP at `/boot`, remaining space ext4 at `/`.
- H310 IT-mode HDDs: one GPT Linux RAID partition each, a single mdraid6
  array `/dev/md/bulk`, XFS at `/srv/bulk`. No spare is assumed.
- Root-owned empty directories: `/srv/bulk/{garage-cold,restic,thanos}`.
  These are future data destinations, not running services or initialized
  repositories. Each future service must require `/srv/bulk` to be mounted.
- Mayastor, hot data, Garage LMDB/metadata and etcd WALs must stay off HDDs.
  Future VMs/metadata require a separately sized and verified SSD tier.

The repo already uses Linux block storage/XFS in the cold path. mdraid6 keeps
that tooling and gives dual parity on aged drives without adding ZFS kernel
compatibility requirements. XFS does not checksum file contents: retain
application integrity checks and off-host copies. RAID6 usable capacity is
approximately `(member count - 2) × smallest member size`, before overhead.
Four 900 GB members yield only about 1.8 TB decimal before overhead, not 40 TB.
Inventory the actual bays and drives; do not extrapolate total owned disks.
RAID does not protect against host loss, deletion or reformatting.

On the workstation, in this flake checkout, stage new files so Nix sees them,
then evaluate without running any partitioning scripts:

```sh
git add configurations/nixos/r720
nice -n 15 nix eval .#nixosConfigurations.r720.config.system.build.toplevel.drvPath
nice -n 15 nix eval .#nixosConfigurations.r720.config.system.build.diskoScript.drvPath
nixfmt --check configurations/nixos/r720/*.nix
statix check configurations/nixos/r720
deadnix --fail configurations/nixos/r720
```

After the owner authorizes erasing **all listed SSD/HDD members**, boot a Linux
rescue ISO in UEFI mode. Put the owner's SSH public key into the rescue root
account, ensure SSH on port 22 is reachable at `<ip>` and verify the target
identity and disk serials again. Keep rescue networking reachable during kexec;
an unconfigured switch LAG can strand the installer. Confirm that any existing
data has been copied off this machine and verified independently.

From the prepared checkout, the install command is exactly:

```sh
nix run github:nix-community/nixos-anywhere -- --flake .#r720 root@<ip>
```

This runs disko and destroys data on **every configured drive**, including the
bulk pool, then installs and reboots. Evaluation success does not validate
device identities, switch configuration or physical hardware. For strict tool
repeatability, record the nixos-anywhere revision used as well as this repo's
commit/flake.lock. No installer has been executed as part of this draft.

For the later **full reformat**, first verify off-host backups, boot the rescue
ISO again, recheck the hardware inventory/IDs and run the **same command** from
the reviewed checkout:

```sh
nix run github:nix-community/nixos-anywhere -- --flake .#r720 root@<ip>
```

This is a whole-machine reformat, not an SSD-only reinstall or data-preserving
upgrade. Do not point it at the installed host's root account: the final SSH
policy deliberately prohibits root login. Routine updates use the owner's
normal NixOS deployment workflow over jake's port 22222 instead.

## Verify after installation

Connect using the reserved LAN address (which may differ from the rescue IP):

```sh
ssh -p 22222 jake@<reserved-lan-ip>
hostnamectl
sudo bootctl status
findmnt /
findmnt /boot
findmnt /srv/bulk
lsblk -o NAME,SIZE,MODEL,ROTA,SERIAL,FSTYPE,MOUNTPOINTS
sudo mdadm --detail /dev/md/bulk
cat /proc/mdstat
sudo xfs_info /srv/bulk
ip -br address
ip route
networkctl status
sudo sshd -T | rg 'port|permitrootlogin|passwordauthentication|allowusers'
nix show-config | rg 'system-features|netrc-file'
systemctl --failed
systemctl status smartd mdmonitor prometheus-smartctl-exporter
systemctl list-timers '*raid*' '*fstrim*'
systemctl is-active k3s frr
```

Expect ext4 root on the SATA SSD, FAT `/boot`,
XFS bulk on mdraid6, no failed services, and **inactive** k3s/FRR. Confirm no
microvm units/guests exist. Check local cached SMART metrics with
`curl -fsS http://127.0.0.1:9633/metrics`; the firewall does not expose the
exporter remotely until a scrape source is explicitly allowed later.

For a bond, inspect `/proc/net/bonding/bond0`: confirm the selected mode,
members and LACP partner/aggregator (or active slave in fallback mode). Test
one cable loss at a time while the console is available. For 10g, verify both
link speeds with ethtool and test reachability to the approved storage peer
from the storage address. Confirm management has the only default route.

Wait for the initial RAID6 parity sync to finish before loading data; then
expect `State : clean`, zero failed members and all members active. Review
`journalctl -t mdadm` and SMART health; test the alert path before real data.
Weekly checks run with a 50,000 KiB/s md sync ceiling. Review the array's
`mismatch_cnt` after a completed check; do not automatically repair mismatches.
Reboot once and verify mount assembly, SSH and network persistence again.

No etcd voter swap, Garage layout change, backup job, Thanos service or CI
enrollment is included. Those require the separate margo-0u0.160 design and
migration review after hardware/SSD/network verification.

References: [Linux bonding modes](https://docs.kernel.org/networking/bonding.html),
[disko mdadm support](https://github.com/nix-community/disko/blob/master/lib/types/mdadm.nix),
[nixos-anywhere reference](https://github.com/nix-community/nixos-anywhere/blob/main/docs/reference.md).
