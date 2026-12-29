#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Compile dotmatrix.frag to Qt 6 RHI .qsb bytecode.
set -euo pipefail
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
qsb=""
for cand in /usr/lib/qt6/bin/qsb /usr/lib/qt6/libexec/qsb "$(command -v qsb 2>/dev/null || true)"; do
    if [[ -n "$cand" && -x "$cand" ]]; then
        qsb="$cand"
        break
    fi
done
if [[ -z "$qsb" ]]; then
    echo "qsb not found; NothingRuntimeIcon will fall back to the plain icon" >&2
    exit 1
fi
exec "$qsb" --glsl 100es,120,150 --hlsl 50 --msl 12 -o "$here/dotmatrix.frag.qsb" "$here/dotmatrix.frag"
