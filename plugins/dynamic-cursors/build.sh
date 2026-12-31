#!/usr/bin/env bash
# Build the shake-to-find pointer plugin into build/plugins/dynamic-cursors.so, without root.
# The commit is the one the project pins for Hyprland 0.57.2 (its hyprpm.toml).
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../.." && pwd)
for_hyprland=0.57.2
rev=244cf683175f43c4144c8131972b810deaa7b977
src=$root/build/src/hypr-dynamic-cursors
out=$root/build/plugins

have=$(pkg-config --modversion hyprland)
if [[ $have != "$for_hyprland" ]]; then
    echo "build.sh: pinned for Hyprland $for_hyprland, but $have is installed." >&2
    echo "Take the new pin from hyprpm.toml in https://github.com/VirtCode/hypr-dynamic-cursors" >&2
    exit 1
fi

export TMPDIR=$root/build/tmp
mkdir -p "$out" "$TMPDIR"
if [[ $(git -C "$src" rev-parse --verify -q HEAD 2>/dev/null) != "$rev" ]]; then
    git init -q "$src"
    git -C "$src" fetch -q --depth 1 https://github.com/VirtCode/hypr-dynamic-cursors "$rev"
fi
git -C "$src" checkout -q --force --detach "$rev"
for patch in "$here"/*.patch; do
    [[ ! -e $patch ]] || git -C "$src" apply "$patch"
done

# Always from scratch: its Makefile does not notice changed headers, and a mix of old and
# new objects takes the compositor down
make -C "$src" clean
make -C "$src" -j"$(nproc)" CXX=g++ EXTRA_CXXFLAGS="-O2 -ffile-prefix-map=$src=. -ffile-prefix-map=$(realpath "$src")=."
# A new file, never overwritten in place: a running Hyprland may have the old one mapped
cp "$src/out/dynamic-cursors.so" "$out/dynamic-cursors.so.new"
rm -f "$out/dynamic-cursors.built-for"
mv "$out/dynamic-cursors.so.new" "$out/dynamic-cursors.so"
# load.lua compares this with the running Hyprland and the size of the file
printf '#include <hyprland/src/version.h>\nGIT_COMMIT_HASH\n' | g++ -E $(pkg-config --cflags hyprland) -x c++ - |
    tail -n1 | tr -d '"' >"$out/dynamic-cursors.built-for"
[[ $(<"$out/dynamic-cursors.built-for") =~ ^[0-9a-f]{40}$ ]]
stat -c %s "$out/dynamic-cursors.so" >>"$out/dynamic-cursors.built-for"
echo "Built $out/dynamic-cursors.so"
