#!/bin/bash
# Runs in the installed test system: how it started, to the serial port, then off.
export TERM=dumb
sleep 3
{
  echo "== booted $(uname -r) $(cat /etc/hostname) $LANG"; cat /proc/cmdline; echo "== clock $(date +%Z)"
  echo "== mounts"; findmnt -rno TARGET,SOURCE,FSTYPE,OPTIONS --real
  echo "== swaps"; cat /proc/swaps
  echo "== disks"; lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT
  echo "== crypt"; for d in $(lsblk -rno PATH,FSTYPE | awk '$2=="crypto_LUKS"{print $1}'); do cryptsetup luksDump "$d" | grep -E 'UUID|PBKDF|Priority|^  [0-9]'; done
  echo "== failed"; systemctl --failed --no-legend --plain
  echo "== files"; cat /etc/fstab /etc/crypttab /etc/vconsole.conf; ls -la /data /home/*; lsattr -d /data/* ; snapper --no-dbus list; cat /var/lib/muda/finish.json
  echo "== end"
} > /dev/ttyS0 2>&1
systemctl poweroff
