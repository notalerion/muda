#!/bin/sh
# Muda's start menu, one part of grub-mkconfig (/etc/grub.d/10_muda): Muda, the same with the spare kernel, Windows, all kernels, and the PC itself.
# The usual kernel comes first, -lts after it. /etc/default/muda-windows: the EFI partitions with Windows, one UUID a line, and
# after it the number of its entry in the firmware when that has to start it.
set -e

args="$GRUB_CMDLINE_LINUX $GRUB_CMDLINE_LINUX_DEFAULT"
kernels=$(cd /boot && for k in vmlinuz-*; do case $k in *-lts) echo "1 $k" ;; *) echo "0 $k" ;; esac; done | sort | cut -d' ' -f2)

entry() { # TITLE CLASS KERNEL INITRD ARGS
  [ -s "/boot/$3" ] && [ -s "/boot/$4" ] || return 0
  cat <<END
menuentry '$1' --class $2 --class gnu-linux --class os {
  load_video
  set gfxpayload=keep
  insmod part_gpt
  insmod ext2
  search --no-floppy --fs-uuid --set=root $GRUB_DEVICE_BOOT_UUID
  linux /$3 $5
  initrd /$4
}
END
}

first=$(echo "$kernels" | head -n1)
entry Muda muda "$first" "initramfs-${first#vmlinuz-}.img" "$args"
spare=$(echo "$kernels" | sed -n 2p)
[ -z "$spare" ] || entry 'Muda, spare start' muda "$spare" "initramfs-${spare#vmlinuz-}.img" "$args"
if [ -r /etc/default/muda-windows ]; then
  while read -r uuid number; do
    cat <<END
menuentry 'Windows' --class windows --class os {
  insmod part_gpt
  insmod fat
  insmod chain
${number:+  if bootnext $number; then reboot; fi
}  search --no-floppy --fs-uuid --set=root $uuid
  chainloader /EFI/Microsoft/Boot/bootmgfw.efi
}
END
  done </etc/default/muda-windows
fi
echo "submenu 'Advanced options' --class submenu {"
for k in $kernels; do
  name=${k#vmlinuz-}
  entry "Muda, $name" muda "$k" "initramfs-$name.img" "$args"
  entry "Muda, $name, all drivers and messages" recovery "$k" "initramfs-$name-fallback.img" "$GRUB_CMDLINE_LINUX"
done
entry 'Muda with simple graphics' recovery "$first" "initramfs-${first#vmlinuz-}.img" "$args nomodeset"
cat <<'END'
}
if [ "$grub_platform" = "efi" ]; then
  menuentry 'Firmware settings' --class efi { fwsetup }
fi
menuentry 'Restart' --class restart { reboot }
menuentry 'Shut down' --class shutdown { halt }
END
