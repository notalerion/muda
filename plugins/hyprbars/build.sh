#!/usr/bin/env bash
# Build the hyprbars title bar plugin into build/plugins/hyprbars.so, without root.
# Upstream: https://github.com/hyprwm/hyprland-plugins (BSD-3-Clause).
# Pinned to the commit verified against Hyprland 0.57.2.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../.." && pwd)
for_hyprland=0.57.2
rev=2e03a09a92ba8b0adcd2840a69d84ffc2174b886
src=$root/build/src/hyprland-plugins
out=$root/build/plugins

have=$(pkg-config --modversion hyprland)
if [[ $have != "$for_hyprland" ]]; then
    echo "build.sh: pinned for Hyprland $for_hyprland, but $have is installed." >&2
    echo "Update rev from https://github.com/hyprwm/hyprland-plugins for Hyprland $have." >&2
    exit 1
fi

export TMPDIR=$root/build/tmp
mkdir -p "$out" "$TMPDIR"
if [[ $(git -C "$src" rev-parse --verify -q HEAD 2>/dev/null) != "$rev" ]]; then
    git init -q "$src"
    git -C "$src" fetch -q --depth 1 https://github.com/hyprwm/hyprland-plugins "$rev"
fi
git -C "$src" checkout -q --force --detach "$rev"
rm -f "$src/hyprbars/fluent.cpp" # added by our patch
for patch in "$here"/*.patch "$here"/patches/*.patch; do
    [[ ! -e $patch ]] || git -C "$src" apply "$patch"
done

# Always rebuild from scratch so stale objects from older Hyprland headers
# never get linked into the plugin.
rm -f "$src"/hyprbars/{hyprbars.so,*.o}
CXXFLAGS="-O2 -std=c++26" make -C "$src/hyprbars" -j"$(nproc)" CXX=g++
# Never overwrite in place: a running Hyprland may have the old .so mapped.
cp "$src/hyprbars/hyprbars.so" "$out/hyprbars.so.new"
rm -f "$out/hyprbars.built-for"
mv "$out/hyprbars.so.new" "$out/hyprbars.so"
# hypr/hyprland.lua compares this with the running Hyprland commit and file size
# before calling hl.plugin.load so a damaged or mismatched .so never crashes startup.
printf '#include <hyprland/src/version.h>\nGIT_COMMIT_HASH\n' | g++ -E $(pkg-config --cflags hyprland) -x c++ - |
    tail -n1 | tr -d '"' >"$out/hyprbars.built-for.new"
[[ $(<"$out/hyprbars.built-for.new") =~ ^[0-9a-f]{40}$ ]]
stat -c %s "$out/hyprbars.so" >>"$out/hyprbars.built-for.new"
mv "$out/hyprbars.built-for.new" "$out/hyprbars.built-for"
echo "Built $out/hyprbars.so"
