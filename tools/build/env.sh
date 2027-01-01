#!/usr/bin/env bash
# Print the environment needed to run the shell from a local prefix.
#
#   eval "$(tools/build/env.sh)" && qs -p "$MUDA_SHELL"
#   eval "$(tools/build/env.sh build/prefix-ref)" && ...     another prefix
#
# Only for a nested session with its own XDG_RUNTIME_DIR, started under a private
# session bus (dbus-run-session): dconf and D-Bus calls reach the real desktop
# through the login bus, whatever the XDG directories say.
#
# The XDG directories point into build/run (in a sandbox into its home), where a first config.json turns off
# every system theming target (GTK, Chromium, terminals...). HOME stays real.
# Libraries are found through their rpath; LD_LIBRARY_PATH is not needed.
set -euo pipefail

# `false` makes the caller's eval fail too, so `&& qs` does not run
refuse() { echo "env.sh: $1" >&2; echo false; exit 1; }

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
prefix=$(cd "${1:-${MUDA_PREFIX:-$root/build/prefix}}" && pwd) || refuse "no such prefix"
qml=$prefix/lib/qt6/qml
run=$root/build/run
data=$run/data
# A sandbox has a home of its own: fonts are there, and sandboxes must not share state
[[ ! -e /run/muda-nested ]] || run=$HOME/muda-run data=$HOME/.local/share

[[ -f $qml/Caelestia/qmldir ]] || refuse "no build in $prefix"
# A login session keeps its runtime directory under /run/user, a nested one must not
[[ $(realpath -m "${XDG_RUNTIME_DIR:-/run/user}") != /run/user* ]] ||
    refuse "this is the real desktop session (XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-unset})"

# Target names: k_targets in caelestia-lib src/theme/theme.cpp
config=$run/config/caelestia/config.json
if [[ ! -e $config ]]; then
    mkdir -p "${config%/*}"
    targets=
    for t in terminal hypr discord spicetify pandora fuzzel btop nvtop htop gtk qt warp chromium zed cava; do
        targets+="${targets:+, }\"$t\": false"
    done
    echo "{ \"theme\": { \"targets\": { $targets } } }" >"$config"
fi

printf 'export %s=%q\n' \
    MUDA_SHELL "$prefix/etc/xdg/quickshell/caelestia" \
    QML_IMPORT_PATH "$qml" \
    QML2_IMPORT_PATH "$qml" \
    XDG_CONFIG_HOME "$run/config" \
    XDG_DATA_HOME "$data" \
    XDG_STATE_HOME "$run/state" \
    XDG_CACHE_HOME "$run/cache"
