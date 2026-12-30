#!/usr/bin/env bash
# Warm Qt's QML disk cache (.qmlc / .jsc) for installed shell/ and prototype/ files
# at their canonical paths so first start uses compiled bytecode from disk.
#
#   tools/build/warm-qmlc.sh [RELEASE_OR_ROOT [CACHE_HOME]]
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
base=$(cd "${1:-$root}" && pwd)
cache_home=${2:-${XDG_CACHE_HOME:-${HOME:-/tmp}/.cache}}

command -v qs >/dev/null 2>&1 || exit 0

prefix=$base/build/prefix
qml_dir=$prefix/lib/qt6/qml
shell_dir=$prefix/etc/xdg/quickshell/caelestia
proto_dir=$base/prototype/profiles

[[ -d $shell_dir ]] || exit 0
if [[ -e $prefix/lib/qt6/qml-local/qs/start/Main.qml ]]; then # the path it is loaded by (local-qml.py)
    shell_dir=$(realpath "$prefix/lib/qt6/qml-local")/qs
    qml_dir=${shell_dir%/qs}:$qml_dir
fi
mkdir -p "$cache_home"

work=$(mktemp -d "${TMPDIR:-/tmp}/muda-qmlc.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
list_file=$work/files.txt
find -L "$shell_dir" ${proto_dir:+"$proto_dir"} -type f -name '*.qml' \
    ! -path '*/slots/*/broken/*' 2>/dev/null >"$list_file" || true

[[ -s $list_file ]] || exit 0

cat >"$work/shell.qml" <<'QML'
import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    settings.watchFiles: false

    FileView {
        id: listView
        path: Quickshell.env("MUDA_QMLC_LIST")
        blockLoading: true
        printErrors: false
    }

    Timer {
        interval: 1
        running: true
        repeat: false
        onTriggered: {
            const lines = listView.text().split("\n");
            let ok = 0;
            for (let i = 0; i < lines.length; i++) {
                const p = lines[i].trim();
                if (p === "")
                    continue;
                try {
                    const c = Qt.createComponent("file://" + p, Component.PreferSynchronous);
                    if (c) {
                        if (c.status === Component.Ready)
                            ok++;
                        c.destroy();
                    }
                } catch (e) {}
            }
            Qt.exit(0);
        }
    }
}
QML

(
    export QT_QPA_PLATFORM=offscreen
    export XDG_CACHE_HOME=$cache_home
    export QML_IMPORT_PATH=$qml_dir${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}
    export QML2_IMPORT_PATH=$QML_IMPORT_PATH
    export MUDA_QMLC_LIST=$list_file
    unset QML_DISABLE_DISK_CACHE
    timeout -k 5 25 qs -p "$work/shell.qml" >/dev/null 2>&1 || true
)
