# The Muda system
Owner's decisions, 30 December 2026: base **CachyOS** (its kernel and packages), for personal use; one **ISO** for the USB, like that of the ROG laptop; our own installer window with the look of the boot menu (`os/grub`).
No pentesting tools, no BlackArch. One program for each job, nothing twice, no vim. Browser: LibreWolf, protected, WebRTC off.
Steady by: `linux-cachyos-lts` as second kernel, a restore point before each update, going back when a start fails.

## What gets installed
- `os/packages/system.txt`, `muda.txt`, `programs.txt`: always. `choice-*.txt`: what is ticked on the programs page. `os/skel/`: first files of each user.
- Graphics and Wi-Fi: `chwd -a` of CachyOS inside the new system. The rest of a computer: `modules/devices/devices.py needs`, which reads `drivers/*/device.json`; a new device is one more file (docs/DEVICES.md).
- Java 21 (Temurin), Node and pnpm come through mise at the first internet connection, Rust through rustup.

# What the installer does with the disks
`ui/` is the look only: values are made up and nothing is touched. `muda-install` will get these answers as `plan.json`.

- **System disk**: free space beside Windows (size chosen), or the whole disk. EFI + `/boot` + btrfs.
- **Second disk**: left alone unless chosen; then erased. One btrfs, one subvolume per place (projects, games, virtual machines, backups, extra memory), so they share the space. Virtual machines and swap without copy-on-write. Its mounts never stop the start of the PC when the disk is missing.
- **Extra memory**: zram always, in RAM. The 16 GB swap file has a lower priority and lies on the chosen disk.
- **Lock** (LUKS2, argon2id), the owner of the PC chooses:
  - `all`: password at the start; the second disk opens with a key file kept on the locked system disk, the password is its second key.
  - `second`: no question at the start; the second disk asks. No key file on the open system disk, and a swap file on an open disk gets a random key at each start.
  - `none`.
  - The disk password is that of the sign-in or its own. A recovery key is always made and has to be confirmed.
- **Before writing**: USB verified, disks compared by serial number, all other disks read-only. "Beside Windows" has no code that deletes.
- Tried only on made-up disks in QEMU until every byte outside our part stays the same.
