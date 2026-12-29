#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Build the Explorer look for Dolphin into build/plugins, without root
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../.." && pwd)
cmake -S "$here" -B "$root/build/obj/explorer" -G Ninja -DCMAKE_BUILD_TYPE=Release >/dev/null
cmake --build "$root/build/obj/explorer"
mkdir -p "$root/build/plugins"
install -m 644 "$root/build/obj/explorer/muda-explorer.so" "$root/build/plugins/muda-explorer.so"
