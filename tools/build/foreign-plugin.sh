# shellcheck shell=bash
# SPDX-License-Identifier: GPL-3.0-or-later
# For the build.sh of a plugin that others write: its source at the commit that fits the one Hyprland it was checked with, and our patches
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
out=$root/build/plugins
export TMPDIR=$root/build/tmp
mkdir -p "$out" "$TMPDIR"

foreign_source() {
    local checked_with=$1 address=$2 commit=$3 have
    have=$(pkg-config --modversion hyprland)
    [[ $have == "$checked_with" ]] || { echo "pinned for Hyprland $checked_with, but $have is installed: take the new commit from $address" >&2; exit 1; }
    src=$root/build/src/${address##*/}
    if [[ $(git -C "$src" rev-parse --verify -q HEAD 2>/dev/null) != "$commit" ]]; then
        git init -q "$src"
        git -C "$src" fetch -q --depth 1 "$address" "$commit"
    fi
    git -C "$src" checkout -q --force --detach "$commit"
    git -C "$src" apply "${@:4}"
}
