#!/usr/bin/env bash
# The boot menu in a real GRUB, in a virtual computer. usage: os/test/grub-shot.sh OUT.png [WIDTHxHEIGHT] [DOWN_PRESSES]
cd "$(dirname "$(readlink -f "$0")")/../.." || exit 1
out=$(realpath -m "$1"); size=${2:-1920x1080}; down=${3:-0}; mkdir -p "$(dirname "$out")"
docker run --rm --network none --memory 2g --cpus 4 --device /dev/kvm -v "$PWD/os:/os:ro" -v "$(dirname "$out"):/out" muda-os-test bash -c '
  set -e; mkdir -p /i/boot/grub/themes; cp -r /os/grub/muda /i/boot/grub/themes/; cp /os/test/menu.cfg /i/boot/grub/grub.cfg; sed -i "s/@SIZE@/'"$size"'/" /i/boot/grub/grub.cfg
  grub-mkrescue -o /m.iso /i >/dev/null 2>&1
  cp /usr/share/edk2/x64/OVMF_VARS.4m.fd /v.fd
  qemu-system-x86_64 -enable-kvm -m 512 -drive if=pflash,format=raw,readonly=on,file=/usr/share/edk2/x64/OVMF_CODE.4m.fd -drive if=pflash,format=raw,file=/v.fd \
    -cdrom /m.iso -vga none -device VGA,edid=on,xres='"${size%x*}"',yres='"${size#*x}"',vgamem_mb=64 -display none -monitor unix:/mon,server,nowait -daemonize
  m(){ { echo "$1"; sleep .4; } | socat - unix-connect:/mon >/dev/null; }
  for i in $(seq 40); do sleep .5; m "screendump /s.ppm"; [ "$(magick /s.ppm -format "%w%[fx:mean>0.04]" info:)" = "'"${size%x*}"'1" ] && break; done
  sleep 1; for i in $(seq '"$down"'); do m "sendkey down"; done
  m "screendump /s.ppm"; sleep .5; magick /s.ppm /out/'"$(basename "$out")"'; chown '"$(id -u):$(id -g)"' /out/'"$(basename "$out")"
