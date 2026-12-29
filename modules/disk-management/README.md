# Disk Management (`modules/disk-management`)

One Quickshell window; the shell need not run. `open` starts it. The window parts are those of `modules/twins/kit` (link `kit`).

Study: `diskmgmt.msc` has a menu row, the list of volumes above (Volume, Layout, File System, Status, Capacity, Free Space,
% Free) and the disks below: a grey box with number, kind, size and state, then a bar per partition with a coloured strip, dark blue for
a partition and black for a gap. Right click on any of them opens its menu, and a legend stands at the bottom.
Searched before writing: KDE Partition Manager and GNOME Disks (GPL) are whole programs with their own look and no part to take over.

`disks.py` asks UDisks2 over D-Bus: mount, unmount, name, mount at start. Format, delete, extend and shrink are greyed with
"Not yet"; nothing in the file can do them. The volume the system runs from can neither be unmounted nor named, and neither can
be named what fstab finds by its name. "Mount at start" lets UDisks2 write a line into `/etc/fstab` (UUID, `nofail`, 10 s of patience, marked `x-muda`); only lines
with that mark are taken away again.
