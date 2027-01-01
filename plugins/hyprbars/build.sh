#!/usr/bin/env bash
# The title bars into build/plugins, without root. Upstream is BSD-3-Clause.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
. "$here/../../tools/build/foreign-plugin.sh"
foreign_source 0.57.2 https://github.com/hyprwm/hyprland-plugins 2e03a09a92ba8b0adcd2840a69d84ffc2174b886 "$here/patches/muda.patch"
cp "$here"/*.{cpp,hpp} "$src/hyprbars/"
make -C "$src/hyprbars" -f "$root/tools/build/hyprland-plugin.mk" NAME=hyprbars OUT="$out/hyprbars.so" JOBS="$(nproc)" \
    PACKAGES="pixman-1 libdrm libinput libudev wayland-server xkbcommon cairo hyprgraphics" \
    OBJECTS="main.o barDeco.o BarPassElement.o fluent.o pictures.o press.o frame.o shadow.o start.o"
