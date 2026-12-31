#!/usr/bin/env bash
# shellcheck disable=SC2034
iso_name=muda
iso_label=MUDA_$(date +%Y%m)
iso_publisher="Muda <https://github.com/notalerion/muda>"
iso_application="Muda, live and installer"
iso_version=${MUDA_VERSION:-$(date +%Y.%m.%d)}
install_dir=muda
bootmodes=(uefi.grub)
pacman_conf=pacman.conf
airootfs_image_type=squashfs
airootfs_image_tool_options=(-comp zstd -Xcompression-level 19 -b 1M -wildcards -e 'var/cache/muda/*')
# No automatic mounts of what is on the disks of the computer; changes live in up to half of the memory
kernel_params_x86_64="quiet splash systemd.gpt_auto=0 copytoram=n cow_spacesize=50%"
# mkarchiso makes these folders readable for everybody before their packages come; this is what the packages want
file_permissions=(["/root"]="0:0:750" ["/etc/sudoers.d"]="0:0:750")
