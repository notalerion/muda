#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Build the helpers into build/plugins, without root. Needs cargo (package rust).
# Crates are kept in build/src, so a rebuild works offline.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../.." && pwd)
mkdir -p "$root/build/plugins" "$root/build/src/cargo"
export CARGO_HOME=$root/build/src/cargo CARGO_TARGET_DIR=$root/build/obj/muda-core
export RUSTFLAGS="--remap-path-prefix=$root=. ${RUSTFLAGS:-}" # the binary goes into other folders too
cd "$here"
cargo build --release --locked --offline 2>/dev/null || cargo build --release --locked
# In one step: a shell that runs may start it at any moment
install -m 755 "$CARGO_TARGET_DIR/release/muda-core" "$root/build/plugins/.muda-core.$$"
mv -f "$root/build/plugins/.muda-core.$$" "$root/build/plugins/muda-core"
