#!/usr/bin/env bash
# The pointer that grows when it is shaken, into build/plugins, without root.
# The commit is the one the project pins for this Hyprland (its hyprpm.toml).
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
. "$here/../../tools/build/foreign-plugin.sh"
foreign_source 0.57.2 https://github.com/VirtCode/hypr-dynamic-cursors 244cf683175f43c4144c8131972b810deaa7b977 "$here"/*.patch

# Always from scratch: its Makefile does not notice changed headers, and a mix of old and
# new objects takes the compositor down
make -C "$src" clean
make -C "$src" -j"$(nproc)" CXX=g++ EXTRA_CXXFLAGS="-O2 -ffile-prefix-map=$src=. -ffile-prefix-map=$(realpath "$src")=."
"$root/tools/build/put-hyprland-plugin" "$src/out/dynamic-cursors.so" "$out/dynamic-cursors.so"
