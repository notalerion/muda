FROM archlinux:latest
RUN pacman -Syu --noconfirm --needed qemu-base qemu-hw-display-virtio-vga edk2-ovmf grub mtools dosfstools libisoburn imagemagick && pacman -Scc --noconfirm
RUN pacman -Sy --noconfirm --needed socat && pacman -Scc --noconfirm
