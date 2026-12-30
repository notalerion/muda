# The Muda system
Owner's decisions, 30 December 2026: base **CachyOS** (its kernel and packages), for personal use; one **ISO** for the USB, like that of the ROG laptop; our own installer window with the look of the boot menu (`os/grub`).
No pentesting tools, no BlackArch, no games. One program for each job, nothing twice, no vim. Browser: LibreWolf, protected, WebRTC off.
Steady by: `linux-cachyos-lts` as second kernel, a restore point before each update, going back when a start fails.

## What gets installed
- `os/packages/system.txt`, `muda.txt`, `programs.txt`: always. `choice-*.txt`: what is ticked on the programs page. `os/skel/`: first files of each user.
- Graphics and Wi-Fi: `chwd -a` of CachyOS inside the new system. The rest of a computer: `modules/devices/devices.py needs`, which reads `drivers/*/device.json`; a new device is one more file (docs/DEVICES.md).
- Java 21 (Temurin), Node and pnpm come through mise at the first internet connection, Rust through rustup.

# What the installer does with the disks
`ui/` is the look only: values are made up and nothing is touched. `muda-install` gets the answers as `plan.json`, see the end.

- **System disk**: free space beside Windows (size chosen), or the whole disk. EFI + `/boot` + btrfs.
- **Second disk**: left alone unless chosen; then erased. One btrfs, one subvolume per place (projects, virtual machines, backups, extra memory), so they share the space. Virtual machines and swap without copy-on-write. Its mounts never stop the start of the PC when the disk is missing.
- **Extra memory**: zram always, in RAM. The swap file has a lower priority and lies on the chosen disk. It is as large as the memory, at least 4 and at most 16 GB (decision of the owner, 30 December). On a small system disk it is smaller, or there is none: the system keeps 30 GB. A swap partition of the user keeps its size.
- **Lock** (LUKS2, argon2id), the owner of the PC chooses:
  - `all`: password at the start; the second disk opens with a key file kept on the locked system disk, the password is its second key.
  - `second`: no question at the start; the second disk asks. No key file on the open system disk, and a swap file on an open disk gets a random key at each start.
  - `none`.
  - The disk password is that of the sign-in or its own. A recovery key is always made and has to be confirmed.
- **Before writing**: USB verified, disks compared by serial number, all other disks read-only. "Beside Windows" has no code that deletes.
- Tried only on made-up disks in QEMU until every byte outside our part stays the same.

# How the window talks to `muda-install`
As root, in the live system only (`/run/muda-live`). Sizes are bytes. Errors come as sentences to show as they are.
- `muda-install disks`: a list. Each disk has `name`, `serial`, `size`, `table`, `text` (what is on it: "Windows, 620 GB. 380 GB free", "Empty"), `windows`, `empty`, `free` (largest free space), `gaps` (`start`, `size`), `partitions`. `whole`, `beside` and `second` are `""` when the disk can be used that way, else the reason, such as too little free space beside Windows. At least 60 GB must be free. When there is less, "Make room for me" below makes Windows smaller, only when that is safe.
- `muda-install hardware`: `{ name, laptop, known, swap: size of the swap file in GB, parts: [{ name, what, how }] }`, this PC in words.
- With `-` in place of the file of `steps`, `check` and `run` the JSON comes as the first line of stdin; for `run` the passwords are the second. The window (`Live.qml`) does it so: no file is written.
- `muda-install key`: `{ "key": "..." }`, a new recovery key of 8 groups. Ask for it before the installation, show it large, go on only after it was seen, then hand it back on stdin of `run`. It is written nowhere; without it nothing is locked and `run` refuses.
- `muda-install check plan.json`: `{ ok, erased, stays, muda, user }`, lists of sentences for the last page, or `{ "ok": false, "why" }`.
- `muda-install run plan.json --image FILE`: `FILE.sha512` lies beside it. stdin: `{ "password", "disk", "recovery" }`; `disk` only with `ownPassword`, `recovery` only when something is locked. One JSON object a line:
  - `{ "event": "step", "id", "text", "percent" }`: `verify`, `disks`, `copy`, `drivers`, `account`, `start`. `{ "event": "progress", "percent" }`. `{ "event": "later", "text" }`: something waits for internet.
  - `{ "event": "done", "text" }`: "Muda is ready. Take out the USB and restart". It never restarts by itself.
  - `{ "event": "error", "text", "changed", "changes", "log" }`: what went wrong, whether anything on a disk was changed, that in one sentence, and the log. Ends with 1 when nothing was changed, 2 when something was.

`plan.json`, `disk` is `serial`, `size` and `table` copied from `disks`:
```
{ "format": 1,
  "system": { "disk": {}, "mode": "beside", "start": START OF THE GAP, "size": N }   or   { "disk": {}, "mode": "whole" },
  "second": null   or   { "disk": {}, "places": ["projects", "machines", "backups", "memory"] },
  "erase": [serial of each disk that is erased: the system disk if "whole", the second if chosen],
  "lock": "all", "second" or "none", "ownPassword": false,
  "name": "Alex", "user": "alex", "host": "muda",
  "language": "es_ES.UTF-8", "keyboard": "es" or "us:intl", "timezone": "Europe/Madrid", "choices": ["code", "office", "studio"] }
```
`places` names what goes to the second disk; the rest stays on the system disk, and an empty list is refused. `start` and `size` are whole MiB. `user`, `host` and `timezone` may be left out (from the name, `muda`, UTC). The keyboard also counts for the password at the start. Folders: `/data/<place>`, with links in the home folder.

The first start of the desktop does not ask again: `~/.local/state/muda/first-start.json` gets `"answered"` with what was really taken over: `keyboard`, `language` and `you` always, `network` when a saved connection was copied from the live system or the cable works, `programs` when nothing of them waits for internet.

What had no internet is in `/var/lib/muda/finish.json` of the new system: `packages`, `chwd`, `choices`, `services`, `groups`.
Tests: `os/test/disk-check.sh`, in virtual computers only.

# Advanced: `"mode": "custom"`
Separate code (`advanced.py`); the easy ways above keep having none that deletes. The window collects steps, sends the whole list to `steps` after each click and shows what comes back. It never calculates. A second step of the same kind for the same partition takes the place of the first. Undo = the list from before the click. Nothing is written before `run`.

A partition is named `{ "id": PARTUUID, "start", "size" }`, copied from `partitions` of `disks` (field `part`), or by the word a step `make` gave it: `"new1"`. Steps, each with `"disk": SERIAL`:

|Step|Fields|
|---|---|
|`table`|none: the whole disk gets a new, empty table (GPT)|
|`resize`|`part`, `size`: smaller or larger at its end; the start never moves. NTFS, ext4, btrfs|
|`delete`|`part`. A `"new1"` only goes off the list|
|`make`|`start`, `size` (whole MiB, inside one of `gaps`), `as`: `"new1"`|
|`format`|`part`, `fs`: `btrfs`, `ext4`, `exfat`, `ntfs`, `fat32` or `swap`, `label` (may be empty), `lock`: true or false (btrfs, ext4, swap)|
|`name`|`part`, `name`|

Mounts: `{ "disk", "part", "at" }`, `at` is `/`, `/boot`, `/efi`, `/home`, `/data/projects`, `/data/machines`, `/data/backups` or `swap`.
- Needed: `/` (btrfs, 30 GB, formatted here), `/boot` (ext4, 1 GB, formatted here, not locked), `/efi` (FAT32, not locked; one that is there is kept, and only a folder is added). Without `swap` the file lies on `/`.
- `/home` and `/data/...` may be kept with their files if they are ext4 or btrfs and not locked.
- One password and one recovery key for all that is locked. With `/` locked the others open by themselves. Without: `/home` asks at the start, `/data/...` when it is opened. A locked swap gets a new key at each start and needs no password.

Commands:
- `muda-install steps FILE`, FILE: `{ "steps": [], "mounts": [] }`. Gives `{ "ok": true, "steps", "warnings", "mounts", "disks", "erase", "missing" }`:
  - `warnings`: sentences to show first, as a loss: "Windows on DISK will not start any more", when its start files go, also when they lie on another disk than that Windows.
  - `steps`: in the order they will be done (table, smaller, delete, larger, make, format, name), each with `text`, one sentence, and `loses`: true when files are lost. Keep this list instead of yours.
  - `disks`: like the command `disks`, as they would look. New partitions have `part: "new1"`; each partition has `use` (its `at`, or `""`) and `lock`. Each disk has `stays`: what keeps its files, in sentences. `part` stays the name from before, also after a new size.
  - `missing`: sentences, what is still needed before "Next". Empty: ready.
  - `erase`: serials of the disks where something is lost, for the plan.
  - Or `{ "ok": false, "why", "step": NUMBER IN THE LIST SENT, or null }`: the last click was not possible, such as a size below what the files need.
- `muda-install room SERIAL ID`: how far a partition can be resized, `{ "min", "max", "used", "why" }`. `why` is not empty when it cannot be made smaller: BitLocker, hibernated or fast start, not clean, not enough room (Windows keeps 30 GB or 20 % free, whichever is more). `max` still counts. It may take a minute on a full Windows; call it when Resize is opened.
- **The power must not go while a partition changes its size** (seen in the check `power`: a damaged file once, twice an NTFS that could not be opened). So a laptop on battery is refused, the sentence of the step says to make a copy first, and the plan needs `"copy": true`: the tick "I have a copy of my files" on the last page.
- **Make room for me**: `steps` with `{ "room": { "disk", "part", "size": NEW SIZE OF WINDOWS }, "lock": true }` gives the complete `steps` and `mounts` for Muda in the space that gets free.
- **Put Muda here**: `steps` with `"muda": { "disk", "start": of a gap, "lock", "number": of the first new partition }` beside `steps` and `mounts` adds what Muda needs in that space.
- In `disks` each partition also has `part`, `used` (bytes, null when unknown) and `cannot`: `{ "delete", "format", "resize" }`, `""` or the reason for a grey button.

In the plan: `"system": { "mode": "custom" }`, `"steps"`, `"mounts"`, `"erase"` as they came back, and `"disks"`: `{ serial, size, table }` of each disk the steps or mounts name. `second` and `lock` are left out; `recovery` and `disk` on stdin as above when anything is locked. `check` and `run` work as before. A fault also brings `"done"` and `"undone"`, the sentences of the steps that were and were not done: steps cannot be taken back.

# After the installation
A second disk that is locked alone (`"lock": "second"`) is opened after the sign-in: `hypr/hyprland/execs.lua` starts `open/shell.qml` when `/run/muda-data.sock` is there. Only the first user can use that socket; root's `open-disks` gets one line, the password, and answers `open`, `wrong`, `missing` or `failed`. "Open my disk" in Start shows the question again.
