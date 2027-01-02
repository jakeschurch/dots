# Desktop review and migration proposal

**Hold installation.** These commands are for a later supervised maintenance window.
Keep a local operator at the console. No installer or Disko module is imported here.
The shared module in `modules/nixos/mouse-desktop` defaults to disabled. Hosts
can enable `profiles.noctalia.enable` and `profiles.plasma.enable` independently.
The existing `profiles.mouseDesktop.enable = true;` defaults both to on.
Either profile includes the shared apps and device services. Plasma alone uses
SDDM. With both enabled, Noctalia Greeter preselects Umbriel and offers Plasma.
This host enables only Noctalia on Umbriel. It imports the module directly to run
without the personal default module, Home Manager backup policy or Jake's toolchain.
One overlay selects Flit 3 for Solaar’s hid-parser dependency.
No new inputs, Flatpak or RPM apps, Sunshine or unattended updates.
The build plan still contains Flatpak as a dependency of desktop components
including the XDG portal. There is no Flatpak application provisioning.

## Discovery on 2026-12-16

Read-only SSH with the Apollo identity confirmed a Core i9-12900K, PRIME Z790M-PLUS,
about 31 GiB usable RAM, RTX 4060 (Fedora driver 620.85.02), Intel and HDMI audio,
I219-V Ethernet, Kraken cooler and USB gamepad. Check pump/fan behavior before load.
All four DRM connectors reported disconnected. No Wi-Fi adapter, Bluetooth radio
or webcam was evident. Check again with peripherals powered, including monitor
modes, refresh and scale. CUPS has a Brother MFC-J480DW queue. Verify driverless
printing or qualify a driver before switching. Wired access is essential.
Fedora SSH uses port 22 with password authentication off. UID/GID 1000 has
wheel, input, video and uinput access there. Keep ordinary desktop access via
logind and Steam rules. Lauren belongs to wheel and sudo and uses her password
for administration. Jake alone gets passwordless administration and trusted
Nix access on the new system. Preserve Fedora's numeric ownership for both
homes (Lauren 1000:1000, Jake 1001:1001). Confirm Apollo's public key fingerprint.
The desktop uses DHCP on 192.168.5.11/28. Both the
route on Apollo and the SSH peer on Fedora confirmed the routed source
10.10.5.7. Allow port 22222 only from Apollo's deploy node address. Confirm
both reservations and the inter-VLAN rule before migration. Never expose
the port on the WAN.

LightDM runs Budgie Wayland with no autologin configured. Keep password login.
The inventory included 2479 RPMs. Preserve Chrome (default), Firefox, Thunderbird,
Steam and LibreOffice. Replace the three Flatpaks with spotify, guvcview and
zoom-us. Add Bitwarden Desktop with interactive vault sign-in. Replace Nemo,
Atril, Eye of MATE and Parole with Dolphin/Luciole, Okular, Gwenview and VLC.
Review existing MIME overrides in Default Applications and Open With, including
PDF, images, web, mail and video. Retire Fedora maintenance tools, Etcher and
Snapper timers on the new root. No Snaps were installed. Confirm extra services
and game dependencies before cutover. The 14 GiB system Flatpak installation
does not replace per-user data. Inspect /var/lib, /srv, /opt, printer settings,
extra mounts and system game libraries privately before backup.

[wallpaper.jpg](wallpaper.jpg) is the original JPEG used by both active
Fedora swaybg processes on December 16. Use Fill to match the current crop.
Noctalia loads this image as a host default. A wallpaper chosen in Settings
takes precedence.

## Sessions and acceptance

Plasma is disabled. Set `profiles.plasma.enable = true` in `default.nix`
to restore the optional session. Existing user settings stay in place.

The primary session is Umbriel 1.1.0 with Noctalia 5.8.0 and Luciole 1.2.0.
The 46 px inset bar centers workspaces, the clock and media controls.
The side groups include Meeting Bar, Umbriel
Displays, clipboard history, MX Control and Screen Toolkit. The bottom dock
stays visible with 36 px icons. Click to focus a window. The pointer follows
keyboard focus. Drag a title bar to an edge for half the screen or a corner
for a quarter. Drag away to float freely again.

Umbriel keeps the drag area and round controls and hides the title by matching
its text to the bar background. Window borders and active title bars use the
primary wallpaper color. App icons keep their original colors. The focused workspace
and overview badges use tertiary. GTK keeps its app tools. Restart Firefox and Thunderbird
after deployment to pick up their native title bar preferences.

Noctalia syncs wallpaper, palette and display settings to the greeter. Only
Lauren's active local session can run the appearance sync without an admin
prompt. Login still requires a password. Choose **Sync Now** in Noctalia
Greeter settings for an initial copy or run `noctalia msg greeter-sync` as
Lauren. Choose wallpapers suitable for a public login screen.

Scroll the brightness icon to adjust a DDC/CI monitor. Click the moon for
scheduled Night Light or right-click to force it on. Adjust temperatures
in Noctalia Settings → Location → Night Light.

| Shortcut (Super is Cmd) | Action |
| --- | --- |
| Super | Launcher |
| Super+Period | Emoji picker (also right-click the launcher) |
| Super+Shift+/ | Shortcut sheet |
| Super+Up / Super+Shift+Up | Workspace overview / window spread |
| Super+1–9 / Super+Shift+1–9 | Select a workspace / move the window and follow it |
| Super+F / Super+L | Toggle fullscreen / lock |
| Super+S | Drag to select a screenshot region. Press Esc to cancel. |
| Super+V | Clipboard history |
| Super+W | Next wallpaper in the selected folder |
| Super+Shift+R | Reload Umbriel and Noctalia |
| Super+Ctrl+= | Arrange floating windows in equal columns |
| Super+= (or Super+Plus) / Super+Minus / Super+0 | Zoom in / out / reset |
| Super+Ctrl+scroll | Zoom at the pointer |

Workspaces grow dynamically. A number beyond the current list selects
the last workspace. Clockwise from upper left the four
350 ms corners open launcher, switcher, control center and Show Desktop.
Adjust them in Settings → Desktop → Hot Corners.

Press Super and type a panel name directly, such as Bluetooth or Calendar.
Use `/pan` to limit results to panels. These searches also work without a prefix.

| Search | Opens |
| --- | --- |
| Wallpapers, background | Wallpaper picker |
| Wallpaper Rotation, slideshow | Wallpaper folder and rotation settings |
| Brightness, dim | Monitor controls |
| Night Light, warmth | Location settings with Night Light temperatures |
| Sound, volume, microphone | Audio controls |
| Wi-Fi, internet | Network controls |
| Appearance, theme | Appearance settings |
| Screenshot, snip | Select a region to capture, just like Super+S |
| OCR, copy text | Select a region to copy its text to the clipboard |
| Screen Toolkit, color picker, QR code | Screen Toolkit tools |

To rotate a selection, put just those pictures in a folder such as
`~/Pictures/Rotation`. Open Wallpaper Rotation, select the folder under Directories, then
use Automation to set the interval and order and enable rotation. Leave recursive
scanning off to skip subfolders. The picker uses the same folder. Stars pin
favorites in the picker without limiting rotation.

Left-click the monitor icon to change resolution, refresh rate or scale.
Right-click it to arrange displays. Umbriel Displays saves changes immediately
in `~/.config/umbriel/outputs.toml`. This file stays local to the machine.

MX Control uses Solaar to adjust supported Logitech hardware. Reconnect
the receiver after deploying its device rules. Per-app shortcuts and
pointer acceleration in this plugin require Hyprland.

Budgie Desktop View starts only in Umbriel. It displays Home, Trash and
the XDG Desktop folder over Noctalia's wallpaper. Right-click empty space
to change wallpaper or open Noctalia Settings. Uncheck Auto-arrange to
place icons manually. If icons are hidden, check the existing Budgie
Desktop View “show” preference from Fedora.

Open Settings → Calendar → Accounts → Add Account. For Google, enter a
local account ID such as `personal`, select Save and Connect and authorize
in the browser. Meeting Bar uses Noctalia's synced calendar. Left-click
for the agenda and right-click to join. Full-screen reminders default to
off. Keep account details and credentials out of Git.

The Nix-managed Meeting Bar overrides the community copy to keep the agenda
snapshot within the plugin CPU budget. The build runs the upstream tests and
a large-calendar regression test. When updating the pin in `meeting-bar.nix`,
check whether upstream has fixed the repeated calendar reads before carrying
the patch forward.

Screen Toolkit uses Noctalia capture and local Tesseract for English OCR.
Translation, image search and sharing can send data to external services.
Noctalia's saved plugin list overrides the entire system list. Check
`noctalia msg plugins list` after a deploy. If Cursor is disabled, run
`noctalia msg plugins enable vn1k/cursor` in the session, then open Cursor
Themes from the launcher. If the plugin is missing from the list, run
`noctalia msg plugins update community` first.
Verify Luciole colors, readable scaling, light/dark settings and session portals.
Review pinned [Umbriel examples](https://github.com/noctalia-dev/umbriel/blob/v1.1.0/examples/config.toml),
[Noctalia settings](https://github.com/noctalia-dev/noctalia/blob/v5.8.0/docs/user/configuration/index.mdx)
and [Luciole settings](https://github.com/noctalia-dev/luciole/blob/v1.2.0/docs/user/settings.md).

Run each item by mouse in Umbriel. Every unchecked item remains open.

- [ ] Log in, open the launcher, browser, Steam, Bitwarden and office apps.
- [ ] Move, resize, minimize, restore, maximize, switch and close windows. Test dock clicks, corners, overview, workspace movement and Show Desktop.
- [ ] Create folders and shortcuts, rearrange icons, use desktop menus and Trash. Restore deleted files.
- [ ] Browse Downloads, photos and documents, preview, drag, rename, copy and open. Mount and eject USB media.
- [ ] Verify Chrome and Firefox profiles, mail, game saves, controllers, Proton, Vulkan/32-bit graphics and accelerated playback.
- [ ] Pair headphones, change sound and microphone, join Wi-Fi if equipped, print, use Zoom camera and screen sharing.
- [ ] Change monitors, wallpaper, colors, notifications, pins and corner delay. Check clipboard, screenshots, OCR and authentication prompts.
- [ ] Lock, unlock, suspend, resume, restart and power off. Check NVIDIA after resume.
- [ ] Deploy a harmless change with apps open. Confirm session, pins, profile data and settings survive. Test remote diagnosis and rollback.

## Ownership and recovery

Nix owns services, packages, accounts, drivers, login, network policy and
/etc/xdg defaults. Lauren owns writable preferences and all application data.
Avoid linking or replacing her config tree. Existing local choices take priority.
Promote reviewed generic choices only into defaults. Never deploy from preferences.

[Homelab PR #1713](https://git.jakeschurch.com/jake/homelab/pulls/1713)
provisioned a dedicated Forgejo service account, private repository and HTTPS
write token. Confirm the owner is lauren, visibility is private and no other
repositories or organizations grant this account access before provisioning.
Keep main dedicated to desktop.json. Use this sole remote URL
`https://git.jakeschurch.com/lauren/desktop-preferences.git`.

The operator token from the forgejo namespace Secret
`lauren-desktop-preferences-token` is encrypted in
`secrets/desktop-preferences.yaml`. The installed host's Ed25519 public key
is enrolled only for that file. Keep its private key on the machine.
After a reinstall, disable `preferencesEnrolled` in `preferences.nix` until
the new public host key is verified. Convert it with ssh-to-age, replace
`beebs_age` in `.sops.yaml`, run `sops updatekeys secrets/desktop-preferences.yaml`
and verify the recipients before re-enabling it. Rotate the token if the old
host is lost.

sops-nix renders a Git credential file for Lauren under /run with mode 0400.
The system Git config scopes Lauren's username and read-only credential
lookup to this repository for both clone and push. Git reads the file with
`git credential-store get`. Redirects are disabled and sync never prompts.

Clone to ~/.local/state/desktop-preferences as Lauren with no admin
credentials. The timer skips missing clones. It checks every 30 minutes, takes
a lock, exports reviewed fields atomically, commits changes locally and retries
pushes on subsequent runs. Inspect journalctl --user -u desktop-preferences.
A divergent branch requires administrator review. Never force-push or pull into
a running desktop. Test an offline cycle and rejected push before enabling.

The allowlist covers selected sections in ~/.config/{kdeglobals,kwinrc},
~/.local/state/noctalia/settings.toml and ~/.config/luciole/settings.toml.
Noctalia corner switches, delay, reviewed dock and taskbar app IDs and enabled
plugin IDs from `modules/nixos/mouse-desktop/noctalia.toml` can round-trip.
The snapshot also saves reviewed right-side bar widgets, the Cursor widget,
brightness display options, scheduled brightness levels, night light temperatures
and the moon's temperature settings and toggle shortcuts. The monitor's live
hardware brightness stays on the monitor. Plugin settings and the selected cursor theme stay local.
The timer only exports. Restore reads the snapshot on a fresh profile.
Keep custom commands, wallpaper paths, accent palettes, other pins, monitor IDs,
per-folder views, Plasma layout and icon positions in encrypted backup.
Review ~/.config/plasma-org.kde.plasma.desktop-appletsrc and kwinoutputconfig.json
privately. No full config file goes to Git. Restore backed-up home first.
Only for a fresh profile, as Lauren before login, review the latest private
commit and run from its checkout with the reviewed dots source available:

    rtk python3 "$DOTS/modules/nixos/mouse-desktop/preferences.py" restore

Existing destination files block restore. Reconcile newer local changes manually.
Do not publish machine identifiers, inventory or this review without redaction.

## Snapper

The home-only policy matches Fedora’s hourly snapshots and retains five
hourly, seven daily, two weekly and one monthly snapshot. Timeline and number
cleanup use a one-hour minimum age. Keep the NixOS snapshot tree separate
from Fedora's `home/.snapshots`. Do not reuse Fedora's quota group 1/0.
Both trees consume the same Btrfs pool. Monitor free space and keep independent
backups. NixOS generations cover system rollback separately.

## One-time migration backup on Apollo

The Samsung 860 EVO's existing partition holds the Btrfs filesystem
`beebs-backup`. The old GPT label `apollopv` remains. Identify the filesystem
by UUID. Keep it outside Disko and unmounted between sessions. Restic encrypts
the repository. The filesystem itself is unencrypted, so never stage plaintext
on it. Apollo's scheduled home backup uses a different disk and password.

Run from the dots root on Apollo as Jake with Restic and SOPS on PATH.
The password is encrypted for the admin and Apollo. Before copying data,
verify an independent recovery copy of the encrypted file and access to
the admin identity away from Apollo. Never initialize the repository again.

~~~bash
set -euo pipefail
uuid=8bd47447-ce58-4f40-9906-6fa19b4465a6
rtk sudo -n mkdir -p /mnt/beebs-backup
rtk sudo -n mount -t btrfs -o noatime,nodev,nosuid,noexec,nodiscard \
  "/dev/disk/by-uuid/$uuid" /mnt/beebs-backup
rtk proxy test "$(rtk findmnt -rn -M /mnt/beebs-backup -o UUID)" = "$uuid"
export RESTIC_REPOSITORY=/mnt/beebs-backup/restic
export RESTIC_PASSWORD_COMMAND="sops decrypt --extract '[\"password\"]' secrets/restic-beebs.yaml"
rtk restic cat config | rtk jq -er '.id | select(startswith("8bcf2c5377"))'
rtk restic snapshots
~~~

Confirm the repository ID starts with `8bcf2c5377`. A synthetic backup,
full data check, verified restore and comparison of four trees passed on
this disk. The test snapshot was removed and the empty repository reopened
after remount. This does not verify a backup of Fedora.

The path above is local to Apollo. Before the maintenance window arrange
temporary SFTP access restricted to this repository, and a separate empty
restore disk. Verify Apollo's SSH host key on the rescue console and use
the SFTP URL as `RESTIC_REPOSITORY` there. Supply the Restic password via
a private prompt. Keep SOPS identities on Apollo. Verify the same repository
ID from rescue before backing up and remove temporary access after testing.
Size the restore disk for logical data, including repeated snapshot trees.
Stop if either is unavailable. After all clients exit, run
`rtk sudo umount /mnt/beebs-backup` on Apollo.

### Live backup started 2026-12-16

Apollo pulls data over SSH. Restic stores each stream in its own encrypted
snapshot tagged `live-20261216` with host `beebs-dream-pc`. Check
`rtk restic snapshots --tag live-20261216` for **all five** paths before
relying on this set. A single latest snapshot covers only one stream.

- `/partition-table.txt` and `/efi-entries.txt` record the GPT layout and
  firmware boot entries.
- `/boot.tar` includes Fedora /boot and the mounted EFI partition.
- `/home.btrfs` and `/root.btrfs` are independent full Btrfs send streams
  (protocol 2 with compressed data) from read-only snapshots under
  `/root/beebs-backup-20261216` on Fedora. They capture current files,
  excluding nested subvolumes such as Snapper history.

After a full `restic check --read-data`, test each stream with
`restic dump` using its own snapshot ID and path, piped with Bash
`pipefail` into `btrfs receive` on an empty, isolated Btrfs scratch
filesystem with compatible tools. Compare the restored files with the
read-only sources. Restore the boot archive separately and verify both
text records. Keep the original snapshots until verification and review
their space usage. Account for these nested snapshots when planning
the final offline file backup below. Capture changes since the live pass
before cutover.

## Proposed maintenance window

1. Freeze the reviewed dots revision and build the closure before downtime.
   Verify the encrypted backup repository is physically separate,
   accessible from rescue media and large enough for a full restore. Record
   recovery credentials separately. Boot trusted UEFI NixOS live media with
   local console and key-only SSH. Avoid kexec and its lockdown/driver risks.
   Confirm Secure Boot still disabled, installer identity and DHCP reservation.
   Stop on any mismatch. Use a root rescue shell with restic, btrfs-progs,
   efibootmgr, RTK and rsync available. Read variables below as required inputs.

~~~bash
set -euo pipefail
rtk lsblk -f
rtk efibootmgr -v
rtk mokutil --sb-state
dev=/dev/disk/by-uuid/b803aa5c-d27b-424f-b107-aa20944b1c77
esp=/dev/disk/by-uuid/ECD7-92BC
rtk mkdir -p /run/{top,fedora-boot,esp}
rtk mount -o ro,subvolid=5 "$dev" /run/top
rtk mount -o ro,noload /dev/nvme0n1p2 /run/fedora-boot
rtk mount -o ro "$esp" /run/esp
rtk btrfs subvolume list /run/top
rtk btrfs filesystem usage /run/top
rtk df -h /run/esp
rtk findmnt -R /run/top
~~~

2. Confirm p1 FAT32 600 MiB (579 MiB available), p2 ext4 1 GiB, p3 Btrfs
   929.9 GiB (487 GiB available), root and home plus home/.snapshots and
   Snapper children. A snapshot does not recurse into nested subvolumes.
   Review every child. Stop for any additional required data. Reserve at least
   100 GiB for system, generations and growth, plus estimated changed game data.
   Recalculate with actual closure size and metadata usage. Both systems share
   free space. Back up from offline sources to an existing independent Restic
   repository, with credentials supplied privately. Include snapshot history
   if required and budget for scanning repeated trees. Verify every mount is
   represented and compare restored data on a separate empty scratch disk.

~~~bash
: "${RESTIC_REPOSITORY:?}" "${RESTORE_TEST:?}"
rtk restic backup /run/top /run/fedora-boot /run/esp
rtk restic check --read-data
rtk restic snapshots
rtk restic restore "${VERIFIED_ID:?}" --target "$RESTORE_TEST" --verify
for tree in top fedora-boot esp; do
  rtk proxy rsync -aHAXnci --numeric-ids "/run/$tree/" "$RESTORE_TEST/run/$tree/"
done
~~~

3. Require a successful restore, private review of differences, offline backup
   of EFI entries and partition table, tested Fedora boot and explicit go-ahead.
   Keep the source quiescent. Never format, repartition or change the default
   subvolume. Confirm /mnt is empty and unmounted. Abort on name collisions.

~~~bash
rtk umount /run/fedora-boot /run/esp /run/top
rtk mount -o subvolid=5,compress=zstd:1 "$dev" /run/top
for name in nixos-root nixos-store nixos-home; do
  rtk test ! -e "/run/top/$name"
done
rtk btrfs subvolume create /run/top/nixos-root
rtk btrfs subvolume create /run/top/nixos-store
rtk btrfs subvolume snapshot /run/top/home /run/top/nixos-home
# The nested Fedora snapshot subvolume leaves an empty directory on the clone.
rtk rmdir /run/top/nixos-home/.snapshots
rtk btrfs subvolume create /run/top/nixos-home/.snapshots
rtk chmod 0700 /run/top/nixos-home/.snapshots
rtk mount -o subvol=nixos-root "$dev" /mnt
rtk mkdir -p /mnt/{home,nix,boot/efi}
rtk mount -o subvol=nixos-home "$dev" /mnt/home
rtk mount -o subvol=nixos-store "$dev" /mnt/nix
rtk mount "$esp" /mnt/boot/efi
rtk findmnt -R /mnt
rtk stat -c '%n %u:%g' /mnt/home/{lauren,jake}
rtk btrfs subvolume show /mnt/home/.snapshots
rtk ls /mnt/boot/efi/EFI
~~~

4. Stop unless all four destinations match UUID and subvolume, ownership is
   1000:1000 for Lauren and 1001:1001 for Jake, and there is no conflicting
   GRUB vendor directory. Fedora /boot
   stays unmounted. GRUB stores generations on the new root, writes a separate
   ESP directory and uses --no-nvram. Check GRUB can read this Btrfs layout
   on a disposable replica first. Preserve EFI/fedora and EFI/BOOT. Verify
   the rescue key out of band and restrict the installer network. The installer
   runs ssh-copy-id even in install-only mode and sets StrictHostKeyChecking=no.
   Give it access only to a temporary rescue system. On the rescue console
   check /etc/ssh/ssh_host_ed25519_key.pub and ensure the rescue root account
   accepts Apollo's public key. On Apollo, in a dedicated terminal, compare
   the scanned fingerprint against the console before opening the tunnel.
   Do not accept Fedora's key or replace its known_hosts entry.

~~~bash
rtk nix build --no-link .#nixosConfigurations.beebs-dream-pc.config.system.build.toplevel
rescue_hosts=$(rtk mktemp)
rtk ssh-keyscan -t ed25519 192.168.5.11 > "$rescue_hosts"
rtk ssh-keygen -lf "$rescue_hosts"
~~~

   After a match, keep this foreground tunnel open. Confirm the listener belongs
   to that process and the endpoint is the installer before starting the copy.
   Stop immediately if the tunnel exits.

~~~bash
rtk ssh -N -o ExitOnForwardFailure=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$rescue_hosts" -o GlobalKnownHostsFile=/dev/null -o IdentitiesOnly=yes -i ~/.ssh/id_apollo -L 127.0.0.1:22022:127.0.0.1:22 root@192.168.5.11
~~~

   In another Apollo terminal, confirm the forwarded fingerprint matches too.
   Check findmnt on the rescue console again. Run from the reviewed dots tree.

~~~bash
rtk ssh-keyscan -p 22022 -t ed25519 127.0.0.1 | rtk ssh-keygen -lf -
rtk nix run github:nix-community/nixos-anywhere/1.14.0 -- --flake .#beebs-dream-pc --build-on local --phases install -i ~/.ssh/id_apollo -p 22022 --target-host root@127.0.0.1
~~~

   Close the tunnel after installation. Never point this installer at Fedora.

   [Installer 1.14.0](https://github.com/nix-community/nixos-anywhere/blob/1.14.0/src/nixos-anywhere.sh)
   clears all phases on --phases and enables only named entries. Install uses
   nixos-install with /mnt and no root password. Never omit the phase flag.
   Disko mode mount selects mountScript. [Pinned Disko](https://github.com/nix-community/disko/blob/de5708739256238fb912c62f03988815db89ec9a/lib/types/btrfs.nix)
   creates subvolumes in _create separately from _mount. We skip Disko entirely.

5. In rescue set a fresh local password interactively, never copy shadow files.
   Check account ownership, authorized key and generated EFI binary. Verify
   Fedora files against backup. Use only the observed new loader path and
   create a one-shot boot without changing permanent order.

~~~bash
rtk nixos-enter --root /mnt -c 'passwd lauren'
rtk find /mnt/boot/efi/EFI -iname 'grubx64.efi'
rtk efibootmgr --create-only --disk /dev/nvme0n1 --part 1 --label 'NixOS trial' --loader '\EFI\NixOS-boot-efi\grubx64.efi'
rtk efibootmgr -v
rtk efibootmgr --bootnext "${NEW_ENTRY:?}"
rtk sync
rtk umount -R /mnt
rtk umount /run/top
rtk reboot
~~~

6. Check filesystems and SSH from the console. Verify the new SSH host key
   before adding trust. Check Chrome keyring access before launching against
   the clone, browser versions and profile locks, Thunderbird mail and Firefox
   profiles. Never downgrade a modified profile. Preserve .steam symlinks,
   .local/share/Steam, compatdata, userdata, non-cloud saves and external
   libraries. Review .var/app per application and reauthenticate where needed.
   Do not transplant caches, credentials or overwrite fresh profiles blindly.
   Resolve old autostarts and stale desktop IDs only on the clone after approval.

7. From Apollo load the approved admin identity and validate the single node.
   Compare the first connection's fingerprint with the new NixOS console
   fingerprint and accept only an exact match. Deploy-rs requires a known key.
   Never deploy the entire flake during this trial.

~~~bash
rtk ssh -o StrictHostKeyChecking=ask -o ForwardAgent=no -o IdentitiesOnly=yes -i ~/.ssh/id_apollo -p 22222 jake@192.168.5.11 'sudo -n true && findmnt /home && systemctl --failed'
rtk nix run github:serokell/deploy-rs/0dda8bf218e333833cb7490fab343f86c5e26237 -- .#beebs-dream-pc --dry-activate
rtk nix run github:serokell/deploy-rs/0dda8bf218e333833cb7490fab343f86c5e26237 -- .#beebs-dream-pc
~~~

   The default deploy-rs preflight runs all flake checks, including activation
   checks for Apollo and Artemis. For a targeted update, add `--skip-checks`
   after `--` in both deploy commands above. This skips the whole flake
   preflight. Keep the dry activation and rollback settings.

   On activation, the NixOS user service asks the running Umbriel and Noctalia
   session to reload configuration. Check `journalctl --user -u nixos-activation`
   for failures. Log out and back in for new autostart programs or updated
   compositor binaries.

   After one hourly interval check `sudo snapper -c home list` on NixOS and
   confirm both snapper-timeline.timer and snapper-cleanup.timer are active.
   Verify a timeline entry appeared under nixos-home/.snapshots only.
   Keep both rollback mechanisms. Diagnose via SSH with journalctl -b -p warning,
   systemctl status display-manager, nmcli device and nvidia-smi. Reopen updated
   apps, schedule logout for desktop changes and reboot for kernel, GPU driver
   or firmware changes. Schedule network and login service changes with console
   access. After acceptance separately approve permanent EFI order with Fedora
   retained. Until then the next normal boot returns to Fedora.

8. On failure wait for deploy confirmation timeout, check SSH, use the previous
   GRUB generation or run sudo nixos-rebuild switch --rollback if reachable.
   For lost network or failed boot use console and trusted USB. Select Fedora
   (observed 0001, verify anew) via firmware. Before using either home again,
   back up both offline with distinct snapshot IDs, verify restores and compare
   both trees by checksum. Copy new files into a separate recovery directory.
   Resolve conflicts with Lauren and import browser/game changes per app.
   Never mirror with delete or overwrite either original. Keep both roots until
   accepted. A separately approved retirement must inventory nested snapshots,
   verify independent backups and current boot paths, then remove only reviewed
   obsolete entries, directories and subvolumes child-first. Keep the shared ESP.

## Approval gates

- [ ] Publish or push any repository changes after a privacy review.
- [x] Merge Homelab #1713 and encrypt the preferences token.
- [x] Prepare the spare Apollo SSD and initialize the encrypted repository.
- [x] Enroll Dream PC in SOPS for the preferences token.
- [ ] Initialize the local clone and start pushing preferences.
- [ ] Touch Fedora, copy data, stop sessions, boot rescue media or run backups.
- [ ] Prepare storage, run installation, change credentials or EFI, or reboot.
- [ ] Activate or deploy, change boot priority, reconcile data or retire Fedora.

## Local validation log

- Passed nixfmt, statix, deadnix, ShellCheck on embedded scripts, TOML parsing,
  git diff --check and `rtk python3 modules/nixos/mouse-desktop/test-preferences.py`.
  The test checks allowlisting, private fields, rejection of an unreviewed value,
  round trip, stable exports and refusal to replace an existing file. A disposable
  Git checkout with a stubbed failing push retried without duplicating commits,
  committed a changed setting and rejected an unrelated destination. Synthetic
  HTTPS credential lookups matched only the intended path.
- The shared Nix store reported an invalid path and database contention.
  In a disposable local Nix store the original flake passed
  `rtk nix flake check --offline --no-build --no-write-lock-file` on
  x86_64-linux, including Apollo, Artemis, this host and evaluation of both
  deploy checks. ARM outputs were skipped. The checks were not built.
- Evaluated the NixOS system, MIME defaults and deploy-rs activation path.
  Validated the new node against the pinned deploy-rs JSON schema separately.
  A combined offline JSON export also needed Apollo's GDB in the isolated
  store, so the schema test was limited to the new node. Checked SSH options
  with ssh -G, Apollo's source rule, both rollback flags and absence of
  diskoScript. No changes to other host definitions.
- Both portal configurations were present, including KDE, Umbriel, Luciole
  and GTK. The pinned
  [Umbriel portal policy](https://github.com/noctalia-dev/xdg-desktop-portal-umbriel/blob/v1.1.0/data/umbriel-portals.conf)
  selects Luciole for file dialogs with a GTK fallback. The dry run selected
  NVIDIA open 620.85.02 for kernel 6.18.68, matching the Fedora driver version.
- ShellCheck passed on the generated shell scripts. systemd-analyze verified
  the timer and service syntax with ExecStart pointed at the extracted script.
  Bash syntax checks covered the command blocks. No migration commands ran.
- The full NixOS closure built on Apollo at dots revision `58a81c`
  (18.4 GiB according to `nix path-info -Sh`). Verified the kernel, initrd,
  activation program, both Snapper timers and the display manager's Umbriel
  and Plasma session entries. The greeter selects Umbriel by default.
  VM testing was skipped. Require executable deploy checks and graphical testing before
  migration. Real synchronization, NVIDIA, peripherals and recovery remain
  unqualified. Test the installer and fallback on a disposable disk replica.
