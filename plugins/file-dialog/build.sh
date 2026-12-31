#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Build "Open file" and "Save as" of other programs into build/plugins, without root
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../.." && pwd)
cmake -S "$here" -B "$root/build/obj/file-dialog" -G Ninja -DCMAKE_BUILD_TYPE=Release >/dev/null
cmake --build "$root/build/obj/file-dialog"
mkdir -p "$root/build/plugins"
for program in muda-file-dialog muda-file-portal; do
    install -m 755 "$root/build/obj/file-dialog/$program" "$root/build/plugins/.$program.$$"
    mv -f "$root/build/plugins/.$program.$$" "$root/build/plugins/$program"
done
